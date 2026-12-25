package com.koreanlearning.quiz;

import static com.koreanlearning.quiz.QuizDtos.*;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.common.Page;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class QuizRepository {
    record Quiz(UUID id, LocalDate start, String timezone, List<Snapshot> questions) {}
    record Result(UUID id, Quiz quiz, Instant submitted, Map<UUID,String> answers, Report report) {}

    private final JdbcClient jdbc;
    private final ObjectMapper json;

    QuizRepository(JdbcClient jdbc, ObjectMapper json) {
        this.jdbc = jdbc;
        this.json = json;
    }

    Optional<Quiz> weekly(UUID user, LocalDate start) {
        return jdbc.sql("SELECT id AS quiz_id,week_start,timezone,questions FROM weekly_quizzes WHERE user_id=:user AND week_start=:start")
                .param("user",user).param("start",start).query(this::quiz).optional();
    }

    void create(UUID user, LocalDate start, String timezone, List<Snapshot> questions) {
        jdbc.sql("""
                INSERT INTO weekly_quizzes(user_id,week_start,timezone,questions)
                VALUES (:user,:start,:zone,CAST(:questions AS jsonb)) ON CONFLICT (user_id,week_start) DO NOTHING
                """).param("user",user).param("start",start).param("zone",timezone).param("questions",encode(questions)).update();
    }

    Optional<Quiz> quiz(UUID user, UUID id) {
        return jdbc.sql("SELECT id AS quiz_id,week_start,timezone,questions FROM weekly_quizzes WHERE user_id=:user AND id=:id")
                .param("user",user).param("id",id).query(this::quiz).optional();
    }

    Optional<Result> byQuiz(UUID user, UUID quiz) {
        return result("a.quiz_id",user,quiz,false);
    }

    void start(UUID user, UUID quiz) {
        jdbc.sql("INSERT INTO quiz_attempts(user_id,quiz_id) VALUES (:user,:quiz) ON CONFLICT (quiz_id,user_id) DO NOTHING")
                .param("user",user).param("quiz",quiz).update();
    }

    Optional<Result> attempt(UUID user, UUID id, boolean lock) {
        return result("a.id",user,id,lock);
    }

    private Optional<Result> result(String column, UUID user, UUID id, boolean lock) {
        return jdbc.sql("""
                SELECT a.id,a.quiz_id,a.submitted_at,a.answers,a.report,q.week_start,q.timezone,q.questions
                FROM quiz_attempts a JOIN weekly_quizzes q ON q.id=a.quiz_id
                WHERE a.user_id=:user AND
                """ + column + "=:id" + (lock ? " FOR UPDATE OF a" : ""))
                .param("user",user).param("id",id).query((rs,n) -> new Result(uuid(rs,"id"),quiz(rs,n),
                        instant(rs,"submitted_at"),decode(rs.getString("answers"),new TypeReference<Map<UUID,String>>() {}),
                        decode(rs.getString("report"),new TypeReference<Report>() {}))).optional();
    }

    void submit(UUID user, UUID attempt, Map<UUID,String> answers, Report report) {
        jdbc.sql("""
                UPDATE quiz_attempts SET answers=CAST(:answers AS jsonb),report=CAST(:report AS jsonb),submitted_at=now()
                WHERE id=:id AND user_id=:user
                """).param("id",attempt).param("user",user).param("answers",encode(answers)).param("report",encode(report)).update();
        for (var item : report.items()) {
            if (!item.correct()) {
                jdbc.sql("""
                        INSERT INTO quiz_mistakes(attempt_id,question_id,user_id,front,expected,answer,explanation)
                        VALUES (:attempt,:question,:user,:front,:expected,:answer,:explanation)
                        """).param("attempt",attempt).param("question",item.id()).param("user",user)
                        .param("front",item.prompt()).param("expected",item.expected()).param("answer",item.answer())
                        .param("explanation",item.explanation()).update();
            }
        }
    }

    List<History> history(UUID user) {
        return jdbc.sql("""
                SELECT a.id,q.week_start,a.submitted_at,(a.report->>'score')::int AS score,(a.report->>'total')::int AS total
                FROM quiz_attempts a JOIN weekly_quizzes q ON q.id=a.quiz_id
                WHERE a.user_id=:user AND a.submitted_at IS NOT NULL ORDER BY a.submitted_at DESC LIMIT 26
                """).param("user",user).query((rs,n) -> new History(uuid(rs,"id"),rs.getObject("week_start",LocalDate.class),
                        instant(rs,"submitted_at"),rs.getInt("score"),rs.getInt("total"))).list();
    }

    Page<Mistake> mistakes(UUID user, int page, int size) {
        long offset=Page.offset(page,size);
        String scope="""
                FROM quiz_mistakes m JOIN quiz_attempts a ON a.id=m.attempt_id
                JOIN weekly_quizzes q ON q.id=a.quiz_id AND q.user_id=m.user_id
                WHERE m.user_id=:user AND NOT EXISTS (
                    SELECT 1 FROM jsonb_array_elements(q.questions) AS item
                    CROSS JOIN LATERAL jsonb_array_elements_text(
                        CASE WHEN jsonb_typeof(item->'paidDecks')='array' THEN item->'paidDecks' ELSE '[]'::jsonb END
                    ) AS lock_id
                    WHERE item->'question'->>'id'=m.question_id::text
                      AND NOT EXISTS (
                        SELECT 1 FROM study_paid_decks p WHERE p.user_id=m.user_id AND p.deck_id=lock_id::uuid
                      )
                      AND NOT EXISTS (
                        SELECT 1 FROM study_public_decks p WHERE p.deck_id=lock_id::uuid
                      )
                )
                """;
        long total=jdbc.sql("SELECT count(*) " + scope).param("user",user).query(Long.class).single();
        var items=jdbc.sql("SELECT m.* " + scope + " ORDER BY m.created_at DESC,m.attempt_id,m.question_id LIMIT :size OFFSET :offset")
                .param("user",user).param("size",size).param("offset",offset)
                .query((rs,n) -> new Mistake(uuid(rs,"attempt_id"),uuid(rs,"question_id"),rs.getString("front"),
                        rs.getString("expected"),rs.getString("answer"),rs.getString("explanation"),instant(rs,"created_at"))).list();
        return new Page<>(items,page,size,total);
    }

    private Quiz quiz(ResultSet rs, int n) throws SQLException {
        return new Quiz(uuid(rs,"quiz_id"),rs.getObject("week_start",LocalDate.class),rs.getString("timezone"),
                decode(rs.getString("questions"),new TypeReference<List<Snapshot>>() {}));
    }

    private static UUID uuid(ResultSet rs, String name) throws SQLException { return rs.getObject(name,UUID.class); }
    private static Instant instant(ResultSet rs, String name) throws SQLException {
        var stamp=rs.getObject(name,OffsetDateTime.class);
        return stamp == null ? null : stamp.toInstant();
    }

    private <T> T decode(String value,TypeReference<T> type) {
        if (value == null) return null;
        try { return json.readValue(value,type); }
        catch (JsonProcessingException error) { throw new IllegalStateException("Invalid quiz snapshot",error); }
    }

    private String encode(Object value) {
        try { return json.writeValueAsString(value); }
        catch (JsonProcessingException error) { throw new IllegalStateException("Unable to store quiz snapshot",error); }
    }
}
