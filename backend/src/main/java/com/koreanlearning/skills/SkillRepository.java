package com.koreanlearning.skills;

import static com.koreanlearning.skills.SkillDtos.*;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.common.Page;
import com.koreanlearning.common.Publication;
import com.koreanlearning.user.UserAccount.Level;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class SkillRepository {
    record ExerciseRow(Exercise publicView, String explanation, List<List<String>> orders, List<String> texts,
                       String audioAsset, boolean uploadedAudio, Publication status, UUID author) {}
    record LessonRow(Lesson lesson, UUID author) {}
    record SavedAttempt(UUID user, UUID exercise, int version, String answer, Feedback result) {}

    private static final String EXERCISE_FIELDS = """
            e.id,e.skill,e.level,e.lesson_id,e.prompt,e.explanation,e.tokens,e.accepted_orders,e.accepted_texts,
            e.audio_asset,e.audio_bytes IS NOT NULL AS uploaded_audio,e.status,e.version,e.author_id
            """;

    private final JdbcClient jdbc;
    private final ObjectMapper json;

    SkillRepository(JdbcClient jdbc, ObjectMapper json) {
        this.jdbc = jdbc;
        this.json = json;
    }

    List<LessonRow> lessons(UUID user, Level level, boolean staff) {
        return jdbc.sql("""
                SELECT l.*,p.completed_at FROM grammar_lessons l
                LEFT JOIN lesson_progress p ON p.lesson_id=l.id AND p.user_id=:user AND p.lesson_version=l.version
                WHERE (:staff OR l.status='PUBLISHED') AND (CAST(:level AS text) IS NULL OR l.level=:level)
                ORDER BY l.level DESC,l.title,l.id
                """).param("user",user).param("staff",staff).param("level",level == null ? null : level.name())
                .query(this::lessonRow).list();
    }

    Optional<LessonRow> lesson(UUID id, UUID user, boolean lock) {
        return jdbc.sql("""
                SELECT l.*,p.completed_at FROM grammar_lessons l
                LEFT JOIN lesson_progress p ON p.lesson_id=l.id AND p.user_id=:user AND p.lesson_version=l.version
                WHERE l.id=:id
                """ + (lock ? " FOR UPDATE OF l" : "")).param("id",id).param("user",user).query(this::lessonRow).optional();
    }

    UUID writeLesson(UUID id, UUID author, LessonWrite write, List<Example> examples, List<String> related) {
        return jdbc.sql("""
                INSERT INTO grammar_lessons(id,title,level,topic,explanation_vi,examples,related_words,author_id,status)
                VALUES (:id,:title,:level,:topic,:explanation,CAST(:examples AS jsonb),CAST(:related AS jsonb),:author,'DRAFT')
                ON CONFLICT (id) DO UPDATE SET title=EXCLUDED.title,level=EXCLUDED.level,topic=EXCLUDED.topic,
                explanation_vi=EXCLUDED.explanation_vi,examples=EXCLUDED.examples,related_words=EXCLUDED.related_words,version=grammar_lessons.version+1
                RETURNING id
                """).param("id",id).param("author",author).param("title",write.title()).param("level",write.level().name())
                .param("topic",write.topic()).param("explanation",write.explanationVi()).param("examples",encode(examples)).param("related",encode(related))
                .query(UUID.class).single();
    }

    List<ExerciseRow> exercises(Skill skill, Level level, UUID lesson, boolean staff) {
        return jdbc.sql("SELECT " + EXERCISE_FIELDS + """
                FROM exercises e LEFT JOIN grammar_lessons l ON l.id=e.lesson_id
                WHERE (:staff OR (e.status='PUBLISHED' AND (e.lesson_id IS NULL OR l.status='PUBLISHED')))
                  AND (CAST(:skill AS text) IS NULL OR e.skill=:skill)
                  AND (CAST(:level AS text) IS NULL OR e.level=:level)
                  AND (CAST(:lesson AS uuid) IS NULL OR e.lesson_id=:lesson)
                ORDER BY e.level DESC,e.prompt,e.id
                """).param("skill",skill == null ? null : skill.name()).param("level",level == null ? null : level.name())
                .param("lesson",lesson).param("staff",staff).query(this::exerciseRow).list();
    }

    Optional<ExerciseRow> exercise(UUID id, boolean lock) {
        return jdbc.sql("SELECT " + EXERCISE_FIELDS + " FROM exercises e WHERE e.id=:id" + (lock ? " FOR UPDATE" : ""))
                .param("id",id).query(this::exerciseRow).optional();
    }

    void writeExercise(UUID id, UUID author, ExerciseWrite write, List<Token> tokens, List<List<String>> orders, List<String> answers) {
        jdbc.sql("""
                INSERT INTO exercises(id,skill,level,lesson_id,prompt,explanation,tokens,accepted_orders,accepted_texts,
                    author_id,status)
                VALUES (:id,:skill,:level,:lesson,:prompt,:explanation,CAST(:tokens AS jsonb),
                    CAST(:orders AS jsonb),CAST(:texts AS jsonb),:author,'DRAFT')
                ON CONFLICT (id) DO UPDATE SET level=EXCLUDED.level,lesson_id=EXCLUDED.lesson_id,prompt=EXCLUDED.prompt,
                    explanation=EXCLUDED.explanation,tokens=EXCLUDED.tokens,accepted_orders=EXCLUDED.accepted_orders,
                    audio_asset=CASE WHEN exercises.accepted_texts->>0 IS DISTINCT FROM EXCLUDED.accepted_texts->>0
                        THEN NULL ELSE exercises.audio_asset END,
                    audio_bytes=CASE WHEN exercises.accepted_texts->>0 IS DISTINCT FROM EXCLUDED.accepted_texts->>0
                        THEN NULL ELSE exercises.audio_bytes END,
                    audio_type=CASE WHEN exercises.accepted_texts->>0 IS DISTINCT FROM EXCLUDED.accepted_texts->>0
                        THEN NULL ELSE exercises.audio_type END,
                    accepted_texts=EXCLUDED.accepted_texts,version=exercises.version+1
                """).param("id",id).param("author",author).param("skill",write.skill().name())
                .param("level",write.level().name()).param("lesson",write.lessonId()).param("prompt",write.prompt())
                .param("explanation",write.explanation()).param("tokens",encode(tokens))
                .param("orders",encode(orders)).param("texts",encode(answers)).update();

    }

    void lessonStatus(UUID id, Publication status) {
        jdbc.sql("UPDATE grammar_lessons SET status=:status,version=version+1 WHERE id=:id")
                .param("id",id).param("status",status.name()).update();
    }

    void exerciseStatus(UUID id, UUID lesson, Publication status) {
        jdbc.sql("UPDATE exercises SET status=:status,version=version+1 WHERE id=:id")
                .param("id",id).param("status",status.name()).update();
        if (lesson != null) {
            jdbc.sql("UPDATE grammar_lessons SET version=version+1 WHERE id=:id").param("id",lesson).update();
        }
    }

    Optional<Audio> uploadedAudio(UUID id) {
        return jdbc.sql("SELECT audio_bytes,audio_type FROM exercises WHERE id=:id AND audio_bytes IS NOT NULL")
                .param("id",id).query((rs,n) -> new Audio(rs.getBytes(1),rs.getString(2))).optional();
    }

    void storeAudio(UUID id, Audio audio) {
        jdbc.sql("UPDATE exercises SET audio_bytes=:bytes,audio_type=:type,version=version+1 WHERE id=:id")
                .param("id",id).param("bytes",audio.data()).param("type",audio.mediaType()).update();
    }

    Optional<SavedAttempt> attempt(UUID event) {
        return jdbc.sql("SELECT * FROM exercise_attempts WHERE event_id=:event").param("event",event)
                .query((rs,n) -> new SavedAttempt(uuid(rs,"user_id"),uuid(rs,"exercise_id"),rs.getInt("exercise_version"),
                        decode(rs.getString("answer"),new TypeReference<String>() {}),
                        decode(rs.getString("feedback"),new TypeReference<Feedback>() {}))).optional();
    }

    void recordAttempt(UUID user, UUID exercise, int version, String answer, Feedback feedback) {
        jdbc.sql("""
                INSERT INTO exercise_attempts(event_id,user_id,exercise_id,exercise_version,answer,feedback,correct)
                VALUES (:event,:user,:exercise,:version,CAST(:answer AS jsonb),CAST(:feedback AS jsonb),:correct)
                ON CONFLICT (event_id) DO NOTHING
                """).param("event",feedback.eventId()).param("user",user).param("exercise",exercise)
                .param("version",version).param("answer",encode(answer)).param("feedback",encode(feedback))
                .param("correct",feedback.correct()).update();
    }

    Page<PracticeMistake> mistakes(UUID user,int page,int size) {
        long offset = Page.offset(page,size);
        long total = jdbc.sql("SELECT count(*) FROM exercise_attempts WHERE user_id=:user AND NOT correct")
                .param("user",user).query(Long.class).single();
        var items = jdbc.sql("""
                SELECT e.id,e.skill,e.prompt,a.feedback,a.submitted_at
                FROM exercise_attempts a JOIN exercises e ON e.id=a.exercise_id
                WHERE a.user_id=:user AND NOT a.correct
                ORDER BY a.submitted_at DESC,a.event_id LIMIT :size OFFSET :offset
                """).param("user",user).param("size",size).param("offset",offset)
                .query((rs,n) -> new PracticeMistake(uuid(rs,"id"),Skill.valueOf(rs.getString("skill")),rs.getString("prompt"),
                        decode(rs.getString("feedback"),new TypeReference<Feedback>() {}),instant(rs,"submitted_at"))).list();
        return new Page<>(items,page,size,total);
    }

    boolean solved(UUID user, Exercise ex) {
        return jdbc.sql("""
                SELECT EXISTS (SELECT 1 FROM exercise_attempts WHERE user_id=:user AND exercise_id=:id
                    AND exercise_version=:version AND correct)
                """).param("user",user).param("id",ex.id()).param("version",ex.version()).query(Boolean.class).single();
    }

    void complete(UUID user, UUID lesson, int version) {
        jdbc.sql("""
                INSERT INTO lesson_progress(user_id,lesson_id,lesson_version) VALUES (:user,:id,:version)
                ON CONFLICT (user_id,lesson_id) DO UPDATE SET lesson_version=EXCLUDED.lesson_version,completed_at=now()
                WHERE lesson_progress.lesson_version<>EXCLUDED.lesson_version
                """).param("user",user).param("id",lesson).param("version",version).update();
    }

    WritingResult write(UUID user, WritingAttempt input, String text, int count) {
        jdbc.sql("""
                INSERT INTO writing_attempts(id,user_id,deck_id,text_ko,character_count)
                VALUES (:id,:user,:deck,:text,:count) ON CONFLICT (id) DO NOTHING
                """).param("id",input.eventId()).param("user",user).param("deck",input.deckId())
                .param("text",text).param("count",count).update();
        return jdbc.sql("""
                SELECT id,text_ko,character_count,completed_at FROM writing_attempts
                WHERE id=:id AND user_id=:user AND deck_id IS NOT DISTINCT FROM CAST(:deck AS uuid)
                    AND text_ko=:text AND character_count=:count
                """).param("id",input.eventId()).param("user",user).param("deck",input.deckId())
                .param("text",text).param("count",count)
                .query((rs,n) -> new WritingResult(uuid(rs,"id"),rs.getString("text_ko"),rs.getInt("character_count"),
                        instant(rs,"completed_at"))).optional().orElseThrow(SkillService::conflict);
    }

    private LessonRow lessonRow(ResultSet rs, int row) throws SQLException {
        return new LessonRow(new Lesson(uuid(rs,"id"),rs.getString("title"),Level.valueOf(rs.getString("level")),
                rs.getString("topic"),rs.getString("explanation_vi"),
                decode(rs.getString("examples"),new TypeReference<List<Example>>() {}),
                decode(rs.getString("related_words"),new TypeReference<List<String>>() {}),
                Publication.valueOf(rs.getString("status")),rs.getInt("version"),instant(rs,"completed_at")),uuid(rs,"author_id"));
    }

    private ExerciseRow exerciseRow(ResultSet rs, int row) throws SQLException {
        return new ExerciseRow(new Exercise(uuid(rs,"id"),Skill.valueOf(rs.getString("skill")),Level.valueOf(rs.getString("level")),
                uuid(rs,"lesson_id"),rs.getString("prompt"),decode(rs.getString("tokens"),new TypeReference<List<Token>>() {}),
                rs.getBoolean("uploaded_audio") || rs.getString("audio_asset") != null,rs.getInt("version"),null),rs.getString("explanation"),
                decode(rs.getString("accepted_orders"),new TypeReference<List<List<String>>>() {}),
                decode(rs.getString("accepted_texts"),new TypeReference<List<String>>() {}),rs.getString("audio_asset"),rs.getBoolean("uploaded_audio"),
                Publication.valueOf(rs.getString("status")),uuid(rs,"author_id"));
    }

    private static UUID uuid(ResultSet rs, String column) throws SQLException { return rs.getObject(column,UUID.class); }
    private static Instant instant(ResultSet rs, String column) throws SQLException {
        var value = rs.getObject(column,OffsetDateTime.class);
        return value == null ? null : value.toInstant();
    }

    private String encode(Object value) {
        try { return json.writeValueAsString(value); }
        catch (JsonProcessingException error) { throw new IllegalStateException("Unable to encode learning content",error); }
    }

    private <T> T decode(String value, TypeReference<T> type) {
        try { return json.readValue(value,type); }
        catch (JsonProcessingException error) { throw new IllegalStateException("Invalid persisted learning content",error); }
    }
}
