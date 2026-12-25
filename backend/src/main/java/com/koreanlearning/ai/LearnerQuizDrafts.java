package com.koreanlearning.ai;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.deck.DeckService;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Clock;
import java.time.Duration;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;
import java.util.stream.IntStream;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

@Service
class LearnerQuizDrafts {
    record Summary(UUID id, String title, int count) {}
    record Question(String prompt, List<String> options) {}
    record Draft(UUID id, String title, boolean saved, List<Question> questions) {}
    record Mark(int selectedIndex, int correctIndex, String explanationVi) {}
    record Report(long score, int total, List<Mark> marks) {}

    private record Stored(UUID id, UUID deck, String title, boolean saved, List<AiService.QuizQuestion> questions) {
        Draft preview() {
            return new Draft(id, title, saved,
                    questions.stream().map(question -> new Question(question.prompt(), question.options())).toList());
        }
    }

    private static final String AVAILABLE = " AND (saved_at IS NOT NULL OR created_at > :cutoff)";
    private static final Duration UNSAVED_LIFETIME = Duration.ofDays(1);
    private final JdbcClient jdbc;
    private final ObjectMapper json;
    private final UserService users;
    private final DeckService decks;
    private final TutorService tutor;
    private final Clock clock;

    LearnerQuizDrafts(JdbcClient jdbc, ObjectMapper json, UserService users, DeckService decks,
                       TutorService tutor, Clock clock) {
        this.jdbc = jdbc;
        this.json = json;
        this.users = users;
        this.decks = decks;
        this.tutor = tutor;
        this.clock = clock;
    }

    Draft create(FirebaseIdentity who, TutorDtos.Quiz input) {
        UUID owner = users.active(who).id();
        var questions = tutor.quiz(who, input).questions();
        var deck = decks.studyDeckTitle(owner, input.deckId());
        var row = jdbc.sql("""
                INSERT INTO learner_quiz_drafts(owner_id,deck_id,title,questions,created_at)
                VALUES (:owner,:deck,:title,cast(:questions AS jsonb),:created) RETURNING *
                """).param("owner", owner).param("deck", input.deckId()).param("title", deck)
                .param("questions", json.valueToTree(questions).toString()).param("created", now())
                .query((rs, index) -> stored(rs)).single();
        return row.preview();
    }

    Page<Summary> list(FirebaseIdentity who, int page, int size) {
        UUID owner = users.active(who).id();
        long offset = Page.offset(page, size);
        String where = " FROM learner_quiz_drafts WHERE owner_id=:owner AND saved_at IS NOT NULL";
        var entries = jdbc.sql("SELECT id,title,jsonb_array_length(questions)" + where
                        + " ORDER BY saved_at DESC,id LIMIT :size OFFSET :offset")
                .param("owner", owner).param("size", size).param("offset", offset)
                .query((rs, index) -> new Summary(rs.getObject(1, UUID.class), rs.getString(2), rs.getInt(3))).list();
        long total = jdbc.sql("SELECT count(*)" + where).param("owner", owner).query(Long.class).single();
        return new Page<>(entries, page, size, total);
    }

    Draft get(FirebaseIdentity who, UUID id) {
        return require(users.active(who).id(), id).preview();
    }

    Draft save(FirebaseIdentity who, UUID id) {
        UUID owner = users.active(who).id();
        require(owner, id);
        return jdbc.sql("UPDATE learner_quiz_drafts SET saved_at=coalesce(saved_at,:now)"
                        + " WHERE id=:id AND owner_id=:owner" + AVAILABLE + " RETURNING *")
                .param("id", id).param("owner", owner).param("now", now()).param("cutoff", cutoff())
                .query((rs, index) -> stored(rs)).optional().orElseThrow(LearnerQuizDrafts::missing).preview();
    }

    Report grade(FirebaseIdentity who, UUID id, List<Integer> answers) {
        var questions = require(users.active(who).id(), id).questions();
        if (questions.size() != answers.size() || IntStream.range(0, answers.size()).anyMatch(index ->
                answers.get(index) < 0 || answers.get(index) >= questions.get(index).options().size())) {
            throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_DRAFT_ANSWERS",
                    "Hãy chọn một phương án hợp lệ cho mỗi câu.");
        }
        var marks = IntStream.range(0, questions.size()).mapToObj(index -> {
            var question = questions.get(index);
            return new Mark(answers.get(index), question.correctIndex(), question.explanationVi());
        }).toList();
        long score = marks.stream().filter(mark -> mark.selectedIndex() == mark.correctIndex()).count();
        return new Report(score, marks.size(), marks);
    }

    @Scheduled(fixedDelayString="${app.phase3.cleanup-ms:60000}")
    void prune() {
        jdbc.sql("DELETE FROM learner_quiz_drafts WHERE saved_at IS NULL AND created_at <= :cutoff")
                .param("cutoff", cutoff()).update();
    }

    private Stored require(UUID owner, UUID id) {
        return jdbc.sql("SELECT * FROM learner_quiz_drafts WHERE id=:id AND owner_id=:owner" + AVAILABLE)
                .param("id", id).param("owner", owner).param("cutoff", cutoff())
                .query((rs, index) -> stored(rs)).optional()
                .filter(row -> decks.canStudy(owner, row.deck())).orElseThrow(LearnerQuizDrafts::missing);
    }

    private Stored stored(ResultSet row) throws SQLException {
        try {
            List<AiService.QuizQuestion> questions = json.readValue(row.getString("questions"), new TypeReference<>() {});
            return new Stored(row.getObject("id", UUID.class), row.getObject("deck_id", UUID.class),
                    row.getString("title"), row.getObject("saved_at") != null, questions);
        } catch (JsonProcessingException error) {
            throw new IllegalStateException("Cannot read quiz draft", error);
        }
    }

    private OffsetDateTime now() { return clock.instant().atOffset(ZoneOffset.UTC); }
    private OffsetDateTime cutoff() { return now().minus(UNSAVED_LIFETIME); }

    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND, "QUIZ_DRAFT_NOT_FOUND",
                "Đề không còn khả dụng. Hãy kiểm tra quyền học bộ thẻ hoặc tạo đề mới.");
    }
}
