package com.koreanlearning;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.google.firebase.ErrorCode;
import com.google.firebase.FirebaseApp;
import com.google.firebase.auth.AuthErrorCode;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import com.google.firebase.auth.FirebaseToken;
import java.nio.file.Files;
import java.nio.charset.StandardCharsets;
import java.text.Normalizer;
import java.time.Duration;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import java.util.Base64;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.context.ApplicationContext;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.util.ReflectionTestUtils;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Testcontainers
class PhaseOneApiTest {

    private static final byte[] PNG = Base64.getDecoder().decode(
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jY1sAAAAASUVORK5CYII=");

    @Container
    static final PostgreSQLContainer<?> DB = new PostgreSQLContainer<>("postgres:16-alpine");

    private static final java.nio.file.Path MEDIA_DIRECTORY = createTemporaryDirectory();

    @DynamicPropertySource
    static void configure(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", DB::getJdbcUrl);
        registry.add("spring.datasource.username", DB::getUsername);
        registry.add("spring.datasource.password", DB::getPassword);
        registry.add("app.media.local-directory", MEDIA_DIRECTORY::toString);
    }

    @MockitoBean
    private FirebaseApp firebaseApp;

    @MockitoBean
    private FirebaseAuth firebase;

    @Autowired
    private MockMvc http;

    @Autowired
    private ObjectMapper json;

    @Autowired
    private JdbcClient jdbc;

    @Autowired
    private ApplicationContext application;

    @BeforeEach
    void stubFirebase() throws Exception {
        token("alice", true);
        token("bob", true);
        token("staff", true);
        token("unverified", false);
        when(firebase.verifyIdToken("invalid", false)).thenThrow(new FirebaseAuthException(
                ErrorCode.UNAUTHENTICATED, "Invalid token", null, null, AuthErrorCode.INVALID_ID_TOKEN));
    }

    @Test
    void healthAuthIdempotencyAndPrivateSettings() throws Exception {
        http.perform(get("/actuator/health")).andExpect(status().isOk()).andExpect(jsonPath("$.status").value("UP"));
        http.perform(get("/api/v1/me")).andExpect(status().isUnauthorized());
        http.perform(bearer(get("/api/v1/me"), "invalid")).andExpect(status().isUnauthorized());
        assertThat(sync("alice")).isEqualTo(sync("alice"));
        sync("bob");

        http.perform(bearer(patch("/api/v1/me").contentType("application/json").content("""
                {"displayName":"Học viên A","level":"BEGINNER","role":"ADMIN"}
                """), "alice")).andExpect(status().isOk()).andExpect(jsonPath("$.role").value("USER"));

        http.perform(bearer(patch("/api/v1/me/settings").contentType("application/json").content("""
                {"dailyNewLimit":21,"dailyMinutesGoal":30,"timezone":"Asia/Seoul"}
                """), "alice")).andExpect(status().isOk()).andExpect(jsonPath("$.timezone").value("Asia/Seoul"));
        http.perform(bearer(get("/api/v1/me/settings"), "bob")).andExpect(status().isOk())
                .andExpect(jsonPath("$.timezone").value("Asia/Ho_Chi_Minh"));
        http.perform(bearer(patch("/api/v1/me/settings").contentType("application/json")
                .content("{\"timezone\":\"Invalid/Zone\"}"), "bob")).andExpect(status().isBadRequest());
    }

    @Test
    void imagesEnforceOwnershipAndReferences() throws Exception {
        sync("alice");
        sync("bob");
        String result = http.perform(bearer(multipart("/api/v1/media")
                .file(new MockMultipartFile("file", "avatar.png", "image/png", PNG)).param("purpose", "AVATAR"), "alice"))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.provider").value("local"))
                .andReturn().getResponse().getContentAsString();
        String id = json.readTree(result).get("id").asText();
        String url = "/api/v1/media/" + id;

        http.perform(bearer(get(url + "/content"), "alice")).andExpect(status().isOk());
        http.perform(bearer(get(url + "/content"), "bob")).andExpect(status().isNotFound());
        http.perform(bearer(delete(url), "bob")).andExpect(status().isNotFound());
        http.perform(bearer(avatar(id), "bob")).andExpect(status().isNotFound());
        http.perform(bearer(avatar(id), "alice")).andExpect(status().isOk()).andExpect(jsonPath("$.avatarMediaId").value(id));
        http.perform(bearer(delete(url), "alice")).andExpect(status().isConflict());
        http.perform(bearer(avatar(null), "alice")).andExpect(status().isOk());
        http.perform(bearer(delete(url), "alice")).andExpect(status().isNoContent());
        http.perform(bearer(delete(url), "alice")).andExpect(status().isNoContent());
        http.perform(bearer(get(url), "alice")).andExpect(status().isNotFound());

        http.perform(bearer(multipart("/api/v1/media").file(new MockMultipartFile(
                "file", "invalid.png", "image/png", new byte[]{42})).param("purpose", "AVATAR"), "alice"))
                .andExpect(status().isUnprocessableEntity());
    }

    @Test
    void staffBoundariesStatusChangesAndAudit() throws Exception {
        String adminId = sync("staff");
        String targetId = sync("bob");
        String unverifiedId = sync("unverified");
        jdbc.sql("UPDATE users SET role = 'ADMIN' WHERE id IN (:admin, :unverified)")
                .param("admin", UUID.fromString(adminId)).param("unverified", UUID.fromString(unverifiedId)).update();
        http.perform(bearer(get("/api/v1/admin/users"), "bob")).andExpect(status().isForbidden());
        http.perform(bearer(get("/api/v1/admin/users"), "unverified")).andExpect(status().isForbidden());
        http.perform(bearer(get("/api/v1/admin/users"), "staff")).andExpect(status().isOk());
        http.perform(bearer(access(adminId, "{\"role\":\"USER\"}"), "staff")).andExpect(status().isConflict());

        http.perform(bearer(access(targetId, "{\"role\":\"CONTENT_MANAGER\"}"), "staff")).andExpect(status().isOk());
        http.perform(bearer(get("/api/v1/admin/session"), "bob")).andExpect(status().isOk());
        http.perform(bearer(get("/api/v1/admin/users"), "bob")).andExpect(status().isForbidden());
        http.perform(bearer(access(targetId, "{\"status\":\"SUSPENDED\"}"), "staff")).andExpect(status().isOk());
        http.perform(bearer(get("/api/v1/me"), "bob")).andExpect(status().isForbidden());
        http.perform(bearer(get("/api/v1/admin/audit"), "staff")).andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].action").value("CHANGE_USER_ACCESS"));
    }


    @Test
    void vocabularySearchOwnershipAndCanonicalCards() throws Exception {
        sync("alice");
        sync("bob");
        String apple = Normalizer.normalize("사과", Normalizer.Form.NFD);
        JsonNode matches = read(get("/api/v1/words").param("q", apple), "alice", 200);
        assertThat(matches.path("items").get(0).path("hangul").asText()).isEqualTo("사과");
        JsonNode translation = read(get("/api/v1/words").param("q", "quả táo"), "alice", 200);
        assertThat(translation.path("items").get(0).path("hangul").asText()).isEqualTo("사과");
        JsonNode word = read(body(post("/api/v1/words"), """
                {"hangul":"사과","pos":"NOUN","level":"BEGINNER","meanings":["lời xin lỗi"],
                 "examples":[{"sentenceKo":"사과를 했어요.","translationVi":"Tôi đã xin lỗi."}]}
                """), "alice", 201);
        String wordId = word.path("word").path("id").asText();
        read(get("/api/v1/words/" + wordId), "bob", 404);
        read(post("/api/v1/me/favorites/words/" + wordId), "alice", 204);
        assertThat(read(get("/api/v1/words").param("favorites", "true"), "alice", 200)
                .path("total").asInt()).isEqualTo(1);
        var ownResults = read(get("/api/v1/words").param("q", "lời xin lỗi"), "alice", 200).path("items");
        assertThat(ownResults).anyMatch(item -> wordId.equals(item.path("id").asText()));
        var otherResults = read(get("/api/v1/words").param("q", "lời xin lỗi"), "bob", 200).path("items");
        assertThat(otherResults).noneMatch(item -> wordId.equals(item.path("id").asText()));

        String deck = createDeck("/api/v1/decks", "alice", "FREE");
        String second = createDeck("/api/v1/decks", "alice", "FREE");
        read(get(deck), "bob", 404);
        read(body(patch(deck), json.writeValueAsString(Map.of("title", "Khác", "level", "BEGINNER"))), "bob", 404);
        String standard = translation.path("items").get(0).path("id").asText();
        var details = read(get("/api/v1/words/" + standard), "alice", 200);
        String meaning = details.path("meanings").get(0).path("id").asText();
        String canonical = """
                {"wordId":"%s","meaningId":"%s","direction":"KO_VI"}
                """.formatted(standard, meaning);
        String card = read(body(post(deck + "/cards"), canonical), "alice", 201).path("id").asText();
        assertThat(read(body(post(second + "/cards"), canonical), "alice", 201).path("id").asText()).isEqualTo(card);
        String reverse = read(body(post(deck + "/cards"), canonical.replace("KO_VI", "VI_KO")), "alice", 201).path("id").asText();
        JsonNode moved = read(body(patch(deck + "/cards/" + reverse), json.writeValueAsString(Map.of("position", 0))), "alice", 200);
        assertThat(moved.get(0).path("id").asText()).isEqualTo(reverse);
        assertThat(moved.get(0).path("back").asText()).isEqualTo("사과");
    }

    @Test
    void vocabularyKeepsHighlightAndIllustrationWithWordPermissions() throws Exception {
        role(sync("staff"), "ADMIN");
        sync("alice");
        String collection = "/api/v1/admin/words";
        String input = """
                {"hangul":"책장","pos":"NOUN","level":"BEGINNER","romanization":"chaek-jang",
                 "meanings":["Kệ sách"],"examples":[{"sentenceKo":"📚 책장에 넣어요.","translationVi":"Đặt lên kệ sách.",
                 "highlightStart":%d,"highlightEnd":5}]}
                """;
        read(body(post(collection), input.formatted(1)), "staff", 422);
        var word = read(body(post(collection), input.formatted(3)), "staff", 201);
        assertThat(word.path("examples").get(0).path("highlightStart").asInt()).isEqualTo(3);
        String id = word.path("word").path("id").asText();
        String adminPath = collection + "/" + id;
        String learnerPath = "/api/v1/words/" + id;

        var image = new MockMultipartFile("file", "word.png", "image/png", PNG);
        read(multipart("/api/v1/media").file(image).param("purpose", "WORD_ILLUSTRATION"), "alice", 403);
        String imageId = read(multipart("/api/v1/media").file(image).param("purpose", "WORD_ILLUSTRATION"),
                "staff", 201).path("id").asText();
        var illustration = json.writeValueAsString(Map.of("mediaId", imageId, "version", word.path("version").asInt()));
        var attached = read(body(put(adminPath + "/illustration"), illustration), "staff", 200);
        assertThat(attached.path("illustrationMediaId").asText()).isEqualTo(imageId);
        read(delete("/api/v1/media/" + imageId), "staff", 409);
        read(get(learnerPath + "/illustration"), "alice", 404);
        read(body(patch(adminPath + "/publication"), "{\"status\":\"IN_REVIEW\"}"), "staff", 200);
        read(body(patch(adminPath + "/publication"), "{\"status\":\"PUBLISHED\"}"), "staff", 200);
        var response = http.perform(bearer(get(learnerPath + "/illustration"), "alice"))
                .andExpect(status().isOk()).andReturn().getResponse();
        assertThat(response.getContentAsByteArray()).isEqualTo(PNG);
        assertThat(read(get(learnerPath), "alice", 200).path("examples").get(0).path("highlightEnd").asInt()).isEqualTo(5);
        String deck = createDeck("/api/v1/decks", "alice", "FREE");
        read(body(post(deck + "/cards"), json.writeValueAsString(Map.of("wordId", id, "direction", "KO_VI"))), "alice", 201);
        var session = read(body(post("/api/v1/study-sessions"), json.writeValueAsString(
                Map.of("deckId", deck.substring(deck.lastIndexOf('/') + 1)))), "alice", 200);
        var card = session.path("pending").get(0);
        assertThat(card.path("romanization").asText()).isEqualTo("chaek-jang");
        assertThat(card.path("exampleKo").asText()).isEqualTo("📚 책장에 넣어요.");
        assertThat(card.path("exampleHighlightStart").asInt()).isEqualTo(3);
        assertThat(card.path("exampleHighlightEnd").asInt()).isEqualTo(5);
    }

    @Test
    void catalogRequiresPublicationAndFiltersPaidPreview() throws Exception {
        String admin = sync("staff");
        String manager = sync("alice");
        sync("bob");
        role(admin, "ADMIN");
        role(manager, "CONTENT_MANAGER");
        String staffDeck = createDeck("/api/v1/admin/decks", "alice", "PAID");
        String id = staffDeck.substring(staffDeck.lastIndexOf('/'));
        String catalog = "/api/v1/decks" + id;
        read(get(catalog), "bob", 404);
        read(body(post(staffDeck + "/cards"), """
                {"direction":"KO_VI","front":"하나","back":"Một","preview":true}
                """), "alice", 201);
        read(body(post(staffDeck + "/cards"), """
                {"direction":"KO_VI","front":"둘","back":"Hai","preview":false}
                """), "alice", 201);
        read(body(patch(staffDeck + "/publication"), json.writeValueAsString(Map.of("status", "IN_REVIEW"))), "alice", 200);
        read(body(patch(staffDeck + "/publication"), json.writeValueAsString(Map.of("status", "PUBLISHED"))), "alice", 403);
        read(body(patch(staffDeck + "/publication"), json.writeValueAsString(Map.of("status", "PUBLISHED"))), "staff", 200);
        assertThat(read(get(catalog), "bob", 200).path("canStudy").asBoolean()).isFalse();
        JsonNode cards = read(get(catalog + "/cards"), "bob", 200);
        assertThat(cards.size()).isEqualTo(1);
        assertThat(cards.get(0).path("back").asText()).isEqualTo("Một");
        read(post("/api/v1/me/decks" + id), "bob", 204);
        assertThat(read(get("/api/v1/decks"), "bob", 200).path("total").asInt()).isEqualTo(1);
        read(body(post("/api/v1/study-sessions"), json.writeValueAsString(Map.of("deckId", id.substring(1)))), "bob", 404);
        read(post(catalog + "/copy"), "bob", 403);
        JsonNode audit = read(get("/api/v1/admin/audit"), "staff", 200).path("items");
        assertThat(audit).anyMatch(item -> item.path("action").asText().equals("CHANGE_PUBLICATION")
                && item.path("entityId").asText().equals(id.substring(1))
                && item.path("status").asText().equals("PUBLISHED"));
        read(body(patch(staffDeck + "/publication"), json.writeValueAsString(Map.of("status", "ARCHIVED"))), "staff", 200);
        read(get(catalog), "bob", 404);
        JsonNode direct = read(body(post("/api/v1/admin/decks"), """
                {"title":"Công khai qua liên kết","level":"BEGINNER","visibility":"PUBLIC","allowCopy":true}
                """), "staff", 201);
        String shared = "/api/v1/decks/" + direct.path("id").asText();
        String adminDeck = shared.replace("/v1/", "/v1/admin/");
        String originalCard = read(body(post(adminDeck + "/cards"), """
                {"direction":"KO_VI","front":"셋","back":"Ba"}
                """), "staff", 201).path("id").asText();
        read(body(patch(adminDeck + "/publication"), json.writeValueAsString(Map.of("status", "PUBLISHED"))), "staff", 200);
        assertThat(read(get("/api/v1/catalog/decks").param("q", "Công khai qua liên kết"), "bob", 200)
                .path("total").asInt()).isZero();
        JsonNode copied = read(post(shared + "/copy"), "bob", 201);
        assertThat(copied.path("visibility").asText()).isEqualTo("PRIVATE");
        String copy = "/api/v1/decks/" + copied.path("id").asText();
        read(get(copy), "alice", 404);
        JsonNode copyCard = read(get(copy + "/cards"), "bob", 200).get(0);
        assertThat(copyCard.path("back").asText()).isEqualTo("Ba");
        assertThat(copyCard.path("id").asText()).isNotEqualTo(originalCard);

    }

    @Test
    void reviewPersistsResumesAndCountsEachEventOnce() throws Exception {
        sync("alice");
        sync("bob");
        read(body(patch("/api/v1/me/settings"), """
                {"dailyNewLimit":1,"dailyMinutesGoal":15,"timezone":"Asia/Seoul"}
                """), "alice", 200);
        String deck = createDeck("/api/v1/decks", "alice", "FREE");
        String deckId = deck.substring(deck.lastIndexOf('/') + 1);
        String first = read(body(post(deck + "/cards"), """
                {"direction":"KO_VI","front":"안녕","back":"Chào"}
                """), "alice", 201).path("id").asText();
        read(body(post(deck + "/cards"), """
                {"direction":"KO_VI","front":"감사","back":"Cảm ơn"}
                """), "alice", 201);
        JsonNode session = read(body(post("/api/v1/study-sessions"), """
                {"deckId":"%s","order":"ORDERED"}
                """.formatted(deckId)), "alice", 200);
        String sessionId = session.path("id").asText();
        String sessionPath = "/api/v1/study-sessions/" + sessionId;
        String event = UUID.randomUUID().toString();
        assertThat(session.path("totalCards").asInt()).isEqualTo(1);
        assertThat(session.path("pending").get(0).path("cardId").asText()).isEqualTo(first);
        assertThat(read(get(sessionPath), "alice", 200).path("pending").size()).isEqualTo(1);
        read(get(sessionPath), "bob", 404);
        String rating = """
                {"eventId":"%s","sessionId":"%s","cardId":"%s","rating":"AGAIN","baseVersion":0,"durationMs":1000}
                """.formatted(event, sessionId, first);
        JsonNode result = read(body(post("/api/v1/reviews"), rating), "alice", 200);
        assertThat(result.path("state").asText()).isEqualTo("LEARNING");
        assertThat(result.path("version").asInt()).isEqualTo(1);
        assertThat(read(body(post("/api/v1/reviews"), rating), "alice", 200)).isEqualTo(result);
        read(body(post("/api/v1/reviews"), rating.replace("AGAIN", "GOOD")), "alice", 409);
        read(body(post("/api/v1/reviews"), rating.replace(event, UUID.randomUUID().toString())), "alice", 409);
        assertThat(read(get(sessionPath), "alice", 200).path("summary").path("reviewed").asInt()).isEqualTo(1);
        JsonNode queue = read(get("/api/v1/review/queue").param("deckId", deckId), "alice", 200);
        assertThat(queue.path("newRemaining").asInt()).isZero();
        assertThat(queue.path("cards").size()).isZero();
        JsonNode stats = read(get("/api/v1/me/stats").param("period", "DAY"), "alice", 200);
        assertThat(stats.path("timezone").asText()).isEqualTo("Asia/Seoul");
        assertThat(stats.path("todayReviewed").asInt()).isEqualTo(1);
        assertThat(stats.path("streak").asInt()).isEqualTo(1);
        JsonNode mistakes = read(get("/api/v1/me/mistakes"), "alice", 200);
        assertThat(mistakes.path("items").get(0).path("timesForgotten").asInt()).isEqualTo(1);
        assertThat(read(get("/api/v1/me/mistakes"), "bob", 200).path("total").asInt()).isZero();
        read(post(sessionPath + "/complete"), "alice", 200);
        assertThat(read(body(post("/api/v1/reviews"), rating), "alice", 200)).isEqualTo(result);

        for (int version = 1; version <= 2; version++) {
            String retry = read(body(post("/api/v1/study-sessions"), """
                    {"mistakeCardId":"%s"}
                    """.formatted(first)), "alice", 200).path("id").asText();
            read(body(post("/api/v1/reviews"), """
                    {"eventId":"%s","sessionId":"%s","cardId":"%s","rating":"GOOD","baseVersion":%d}
                    """.formatted(UUID.randomUUID(), retry, first, version)), "alice", 200);
            read(post("/api/v1/study-sessions/" + retry + "/complete"), "alice", 200);
        }
        assertThat(read(get("/api/v1/me/mistakes"), "alice", 200).path("items").get(0).path("improved").asBoolean()).isTrue();
    }

    @Test
    void remindersRespectOptOutAndLogEachOccurrenceOnce() throws Exception {
        sync("alice");
        sync("bob");
        String reminder = read(body(post("/api/v1/reminders"), """
                {"localTime":"23:15","weekdays":[1,2,3,4,5,6,7],"enabled":true}
                """), "alice", 201).path("id").asText();
        read(body(patch("/api/v1/reminders/" + reminder), """
                {"localTime":"20:30","weekdays":[1],"enabled":true}
                """), "bob", 404);
        read(body(put("/api/v1/reminders/preferences"), """
                {"enabled":true,"quietStart":"22:00","quietEnd":"07:00"}
                """), "alice", 200);
        assertThat(read(get("/api/v1/reminders"), "alice", 200).get(0).path("nextRunAt").asText())
                .contains("T00:00:00");
        jdbc.sql("UPDATE study_reminders SET next_run_at=now()-interval '1 second' WHERE id=:id")
                .param("id", UUID.fromString(reminder)).update();
        Object worker = application.getBean("reminderWorker");
        ReflectionTestUtils.invokeMethod(worker, "tick");
        ReflectionTestUtils.invokeMethod(worker, "tick");
        JsonNode inbox = read(get("/api/v1/me/notifications"), "alice", 200);
        assertThat(inbox.size()).isEqualTo(1);
        assertThat(inbox.get(0).path("status").asText()).isEqualTo("IN_APP");
        assertThat(read(get("/api/v1/me/notifications"), "bob", 200).isEmpty()).isTrue();

        read(body(put("/api/v1/reminders/preferences"), json.writeValueAsString(Map.of("enabled", false))), "alice", 200);
        assertThat(read(get("/api/v1/reminders"), "alice", 200).get(0).path("nextRunAt").isNull()).isTrue();
        ReflectionTestUtils.invokeMethod(worker, "tick");
        assertThat(read(get("/api/v1/me/notifications"), "alice", 200).size()).isEqualTo(1);
        String device = read(body(post("/api/v1/me/devices"), """
                {"fid":"test-installation-id","platform":"WEB"}
                """), "alice", 200).path("id").asText();
        read(delete("/api/v1/me/devices/" + device), "alice", 204);
    }

    @Test
    void scansValidateImagesRevisionsAndSaveToAnOwnedDeck() throws Exception {
        sync("alice");
        sync("bob");
        byte[] sample = http.perform(bearer(get("/api/v1/scans/sample-image"), "alice"))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsByteArray();
        var start = read(multipart("/api/v1/scans")
                .file(new MockMultipartFile("file", "sample.png", "image/png", sample)).param("history","true"), "alice", 202);
        String scan = "/api/v1/scans/" + start.path("id").asText();
        read(get(scan),"bob",404);
        var ocr = waitForScan(scan,"READY");
        assertThat(ocr.path("text").asText()).isEqualTo("학교에 갔어요.");
        read(multipart("/api/v1/scans")
                .file(new MockMultipartFile("file","broken.png","image/png",new byte[]{1,2,3})),"alice",422);

        String korean = "🙂 학교에 갔어요.";
        String nfd = Normalizer.normalize(korean,Normalizer.Form.NFD);
        read(body(patch(scan + "/text"),json.writeValueAsString(Map.of("revision",1,"text",nfd))),"alice",200);
        http.perform(bearer(body(post(scan + "/analyze"),json.writeValueAsString(Map.of("revision",2))),"alice"))
                .andExpect(status().is2xxSuccessful());
        var analyzed = waitForScan(scan,"READY");
        assertThat(analyzed.path("text").asText()).isEqualTo(korean);
        assertThat(analyzed.path("result").path("translationVi").asText()).isEqualTo("Tôi đã đến trường.");
        var candidates = analyzed.path("result").path("candidates");
        assertThat(candidates.size()).isEqualTo(2);
        for (var item : candidates) {
            int startOffset=item.path("startOffset").asInt(), endOffset=item.path("endOffset").asInt();
            assertThat(korean.substring(startOffset,endOffset)).isEqualTo(item.path("word").path("surface").asText());
        }
        assertThat(candidates.get(0).path("startOffset").asInt()).isEqualTo(3);
        assertThat(candidates.get(0).path("surfaceRomanization").asText()).isEqualTo("hak-gyo");
        assertThat(candidates.get(1).path("word").path("lemma").asText()).isEqualTo("가다");
        assertThat(candidates.get(1).path("romanization").asText()).isEqualTo("ga-da");
        String selected = json.writeValueAsString(Map.of("revision",2,"startOffset",3,"endOffset",korean.length()-1));
        String selectionPath = scan + "/candidates/selection";
        read(body(post(selectionPath), selected), "bob", 404);
        var selectionTerms = read(body(post(selectionPath), selected), "alice", 200).path("candidates");
        assertThat(selectionTerms.findValuesAsText("surface")).containsExactly("학교", "학교에", "갔어요");
        for (var term : selectionTerms) {
            int at = term.path("startOffset").asInt(), end = term.path("endOffset").asInt();
            assertThat(korean.substring(at, end)).isEqualTo(term.path("word").path("surface").asText());
        }
        assertThat(read(body(post(selectionPath), selected), "alice", 200).path("candidates")).isEqualTo(selectionTerms);
        var selection = Map.of("revision",2,"startOffset",3,"endOffset",6);
        var phrase = read(body(post(scan + "/candidates"),json.writeValueAsString(selection)),"alice",200);
        assertThat(phrase.path("word").path("surface").asText()).isEqualTo("학교에");
        assertThat(phrase.path("id")).isEqualTo(selectionTerms.get(1).path("id"));
        assertThat(read(body(post(scan + "/candidates"),json.writeValueAsString(selection)),"alice",200)
                .path("id")).isEqualTo(phrase.path("id"));

        String save=json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),"revision",2,
                "candidateIds",List.of(candidates.get(0).path("id").asText(),candidates.get(1).path("id").asText()),
                "target",Map.of("newDeckTitle","Từ bản quét")));
        var saved=read(body(post(scan + "/save"),save),"alice",200);
        assertThat(read(body(post(scan + "/save"),save),"alice",200)).isEqualTo(saved);
        var savedGo = saved.path("words").get(1).path("wordId").asText();
        String savedWord = "/api/v1/words/" + savedGo;
        assertThat(read(get(savedWord), "alice", 200).path("romanization").asText()).isEqualTo("ga-da");
        jdbc.sql("UPDATE words SET romanization=NULL WHERE id=:id AND owner_id IS NOT NULL")
                .param("id", UUID.fromString(savedGo)).update();
        String saveAgain = json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),"revision",2,
                "candidateIds",List.of(candidates.get(1).path("id").asText())));
        assertThat(read(body(post(scan + "/save"), saveAgain), "alice", 200).path("words").get(0)
                .path("wordId").asText()).isEqualTo(savedGo);
        assertThat(read(get(savedWord), "alice", 200).path("romanization").asText()).isEqualTo("ga-da");
        String deckId=saved.path("deckId").asText();
        assertThat(read(get("/api/v1/decks/" + deckId + "/cards"),"alice",200).size()).isEqualTo(2);
        var session=read(body(post("/api/v1/study-sessions"),json.writeValueAsString(Map.of("deckId",deckId))),"alice",200);
        assertThat(session.path("pending").size()).isEqualTo(2);
        assertThat(read(get("/api/v1/scans"),"alice",200).path("total").asInt()).isEqualTo(1);
        assertThat(read(get("/api/v1/scans"),"bob",200).path("total").asInt()).isZero();
        read(body(patch(scan + "/text"),json.writeValueAsString(Map.of("revision",2,"text","물 주세요."))),"alice",200);
        read(body(post(scan + "/save"),save),"alice",409);
        read(delete(scan),"alice",204);
        read(get(scan),"alice",404);
        String savedWords = "/api/v1/words?saved=true";
        assertThat(read(get(savedWords), "alice", 200).path("items").findValuesAsText("id"))
                .containsExactlyInAnyOrderElementsOf(saved.path("words").findValuesAsText("wordId"));
        assertThat(read(get(savedWords), "bob", 200).path("items").isEmpty()).isTrue();
        assertThat(read(get("/api/v1/words?q=ga-da"), "alice", 200).path("items").findValuesAsText("id"))
                .contains(savedGo);
        assertThat(read(get("/api/v1/decks/" + deckId + "/cards"),"alice",200).size()).isEqualTo(2);
    }

    @Test
    void demoGivesOwnedChatQuizAndIdempotentWordSaving() throws Exception {
        sync("alice");
        sync("bob");
        String conversation=createTutor("alice");
        read(get(conversation),"bob",404);
        String request=UUID.randomUUID().toString();
        String turn=json.writeValueAsString(Map.of("requestId",request,"text","물 주세요."));
        var response=read(body(post(conversation + "/messages"),turn),"alice",200);
        assertThat(response.path("message").path("text").asText()).contains("주세요");
        assertThat(read(body(post(conversation + "/messages"),turn),"alice",200)).isEqualTo(response);
        String edited=json.writeValueAsString(Map.of("requestId",request,"text","반갑습니다."));
        read(body(post(conversation + "/messages"),edited),"alice",409);
        read(body(post(conversation + "/messages"),turn),"bob",404);
        String path=conversation + "/messages/" + response.path("message").path("id").asText() + "/save";
        String save=json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),"index",0));
        var saved=read(body(post(path),save),"alice",200);
        assertThat(saved.path("words").size()).isEqualTo(1);
        assertThat(response.path("message").path("suggestionReadings").get(1)
                .path("romanization").asText()).isEqualTo("ju-da");
        String savedWater = saved.path("words").get(0).path("wordId").asText();
        assertThat(read(get("/api/v1/words/" + savedWater), "alice", 200)
                .path("romanization").asText()).isEqualTo("mul");
        read(body(post(path),save),"bob",404);
        assertThat(read(body(post(path),save),"alice",200)).isEqualTo(saved);
        assertThat(read(get(conversation),"alice",200).path("messages").size()).isEqualTo(2);
        assertThat(read(get("/api/v1/ai/usage"),"alice",200).path("aiRemaining").asInt()).isEqualTo(29);
        String sampleDeck="63f2dd20-94c9-4fd9-96f8-c9be3a103128";
        String quiz=json.writeValueAsString(Map.of("deckId",sampleDeck,"count",3));
        var questions=read(body(post("/api/v1/ai/quiz-drafts"),quiz),"alice",200).path("questions");
        assertThat(questions.size()).isEqualTo(3);
        assertThat(questions).allMatch(item -> item.path("options").size()==4 && item.path("correctIndex").asInt()>=0);
        read(delete(conversation),"alice",204);
        read(get(conversation),"alice",404);
    }

    @Test
    void learnerQuizCanBeSavedAndGradedWithoutLeakingAnswersInPreview() throws Exception {
        sync("alice");
        sync("bob");
        String collection = "/api/v1/ai/quiz-drafts";
        String deck = "63f2dd20-94c9-4fd9-96f8-c9be3a103128";
        String request = json.writeValueAsString(Map.of("deckId", deck, "count", 2));
        var draft = read(body(post(collection + "/practice"), request), "alice", 201);
        String detail = collection + "/" + draft.path("id").asText();
        assertThat(draft.path("questions").size()).isEqualTo(2);
        assertThat(draft.toString()).doesNotContain("correctIndex", "explanationVi");
        assertThat(read(get(collection), "alice", 200).path("total").asInt()).isZero();
        read(get(detail), "bob", 404);
        read(put(detail + "/saved"), "bob", 404);
        read(body(post(detail + "/submit"), "{\"answers\":[0,1]}"), "bob", 404);
        read(body(post(detail + "/submit"), "{\"answers\":[0]}"), "alice", 422);
        read(body(post(detail + "/submit"), "{\"answers\":[0,4]}"), "alice", 422);
        var report = read(body(post(detail + "/submit"), "{\"answers\":[0,0]}"), "alice", 200);
        assertThat(report.path("score").asInt()).isEqualTo(1);
        assertThat(report.path("marks").get(0).path("explanationVi").asText()).isNotBlank();
        var saved = read(put(detail + "/saved"), "alice", 200);
        assertThat(saved.path("saved").asBoolean()).isTrue();
        assertThat(read(put(detail + "/saved"), "alice", 200)).isEqualTo(saved);
        assertThat(read(get(detail), "alice", 200)).isEqualTo(saved);
        assertThat(saved.toString()).doesNotContain("correctIndex", "explanationVi");
        assertThat(read(get(collection), "alice", 200).path("total").asInt()).isEqualTo(1);
        assertThat(read(get(collection), "bob", 200).path("total").asInt()).isZero();
    }

    @Test
    void quotaReservesAtomicallyAndRetainsFailedPrompts() throws Exception {
        UUID owner=UUID.fromString(sync("alice"));
        String first=createTutor("alice"), second=createTutor("alice");
        jdbc.sql("""
                INSERT INTO ai_quota_counters(user_id,quota_key,day,used)
                VALUES (:user,'AI',cast(now() AT TIME ZONE 'UTC' AS date),29)
                """).param("user",owner).update();
        try (var pool=java.util.concurrent.Executors.newFixedThreadPool(2)) {
            var left=pool.submit(() -> sendTutorStatus(first));
            var right=pool.submit(() -> sendTutorStatus(second));
            assertThat(List.of(left.get(),right.get())).containsExactlyInAnyOrder(200,429);
            String failed=left.get()==429 ? first : second;
            var message=read(get(failed),"alice",200).path("messages").get(0);
            assertThat(message.path("status").asText()).isEqualTo("FAILED");
            assertThat(message.path("text").asText()).isEqualTo("안녕하세요.");
        }
        assertThat(read(get("/api/v1/ai/usage"),"alice",200).path("aiRemaining").asInt()).isZero();
    }

    @Test
    void writingUsesAuthorizedDeckAndEmbedsHangulInWorksheet() throws Exception {
        token("writer",true);
        token("other-writer",true);
        sync("writer");
        sync("other-writer");
        String deck = createDeck("/api/v1/decks","writer","FREE");
        String deckId = deck.substring(deck.lastIndexOf('/')+1);
        read(body(post(deck + "/cards"),"""
                {"direction":"KO_VI","front":"학교","back":"Trường học"}
                """),"writer",201);
        assertThat(read(get("/api/v1/writing/templates").param("deckId",deckId),"writer",200)
                .path("texts").get(0).asText()).isEqualTo("학교");
        read(get("/api/v1/writing/templates").param("deckId",deckId),"other-writer",404);
        String payload = json.writeValueAsString(Map.of("eventId",UUID.randomUUID(),"deckId",deckId,
                "text","학교","characterCount",2));
        var result = read(body(post("/api/v1/writing/attempts"),payload),"writer",200);
        assertThat(read(body(post("/api/v1/writing/attempts"),payload),"writer",200)).isEqualTo(result);
        var pdf = http.perform(bearer(body(post("/api/v1/writing/worksheets"),"""
                {"text":"학교","repetitions":4,"cellMm":16}
                """),"writer")).andExpect(status().isOk()).andReturn().getResponse();
        assertThat(pdf.getContentType()).contains("application/pdf");
        try (var document = org.apache.pdfbox.Loader.loadPDF(pdf.getContentAsByteArray())) {
            assertThat(document.getNumberOfPages()).isEqualTo(1);
            assertThat(new org.apache.pdfbox.text.PDFTextStripper().getText(document)).contains("Phiếu luyện viết","학","교");
            var fonts = document.getPage(0).getResources();
            assertThat(fonts.getFont(fonts.getFontNames().iterator().next()).isEmbedded()).isTrue();
        }
    }

    @Test
    void skillsGradeAcceptedOrdersAndHideRubricsUntilSubmission() throws Exception {
        token("skill-learner",true);
        sync("skill-learner");
        String learner = "skill-learner";
        String sentence = "/api/v1/exercises/51200000-0000-4000-8000-000000000001";
        var exercise = read(get(sentence),learner,200);
        assertThat(exercise.has("acceptedOrders")).isFalse();
        assertThat(exercise.has("explanation")).isFalse();
        Map<String,String> tokens = new java.util.HashMap<>();
        exercise.path("tokens").forEach(item -> tokens.put(item.path("text").asText(),item.path("id").asText()));
        String ordered = json.writeValueAsString(Map.of("eventId",UUID.randomUUID(),"version",1,
                "tokenIds",List.of(tokens.get("사과를"),tokens.get("저는"),tokens.get("먹어요"))));
        var graded = read(body(post(sentence+"/attempts"),ordered),learner,200);
        assertThat(graded.path("correct").asBoolean()).isTrue();
        assertThat(read(body(post(sentence+"/attempts"),ordered),learner,200)).isEqualTo(graded);
        String wrong = json.writeValueAsString(Map.of("eventId",UUID.randomUUID(),"version",1,
                "tokenIds",List.of(tokens.get("먹어요"),tokens.get("사과를"),tokens.get("저는"))));
        assertThat(read(body(post(sentence+"/attempts"),wrong),learner,200).path("correct").asBoolean()).isFalse();
        String lesson = "/api/v1/grammar/lessons/51100000-0000-4000-8000-000000000001";
        var grammar = read(get(lesson),learner,200);
        assertThat(grammar.path("exercises").size()).isEqualTo(1);
        read(post(lesson+"/complete"),learner,422);
        String drill = "/api/v1/exercises/"+grammar.path("exercises").get(0).path("id").asText();
        String answer = Normalizer.normalize("학교에  가요!",Normalizer.Form.NFD);
        String attempt = json.writeValueAsString(Map.of("eventId",UUID.randomUUID(),"version",1,"text",answer));
        assertThat(read(body(post(drill+"/attempts"),attempt),learner,200).path("correct").asBoolean()).isTrue();
        assertThat(read(post(lesson+"/complete"),learner,200).path("completedAt").isTextual()).isTrue();
    }

    @Test
    void staffPublishesListeningAudioWithoutExposingTranscriptBeforeGrading() throws Exception {
        for (String label : List.of("listening-editor","listening-admin","listening-student")) {
            token(label,true);
            sync(label);
        }
        role(sync("listening-editor"),"CONTENT_MANAGER");
        role(sync("listening-admin"),"ADMIN");
        String adminPath = "/api/v1/admin/exercises";
        read(get(adminPath),"listening-student",403);
        String draft = """
                {"skill":"LISTENING","level":"BEGINNER","prompt":"Nghe câu và nhập lại.",
                "explanation":"Câu mẫu có nghĩa là đi đến trường.","tokens":[],"acceptedOrders":[],
                "acceptedTexts":["학교에 가요","학교에 갑니다"]}
                """;
        var created = read(body(post(adminPath),draft),"listening-editor",200).path("exercise");
        String id = created.path("id").asText();
        String item = adminPath+"/"+id;
        String publicPath = "/api/v1/exercises/"+id;
        read(get(publicPath),"listening-student",404);
        read(body(patch(item+"/status"),"{\"status\":\"PUBLISHED\",\"version\":1}"),"listening-editor",403);
        read(body(patch(item+"/status"),"{\"status\":\"PUBLISHED\",\"version\":1}"),"listening-admin",422);
        read(post(item+"/audio/synthesize").param("version","1"),"listening-editor",503);
        byte[] wave = waveFixture();
        assertThat(read(multipart(item+"/audio").file(new MockMultipartFile("file","test.wav","audio/wav",wave))
                .param("version","1"),"listening-editor",200).path("exercise").path("audioAvailable").asBoolean()).isTrue();
        read(body(patch(item+"/status"),"{\"status\":\"IN_REVIEW\",\"version\":2}"),"listening-editor",200);
        read(body(patch(item+"/status"),"{\"status\":\"PUBLISHED\",\"version\":3}"),"listening-admin",200);
        var listing = read(get(publicPath),"listening-student",200);
        assertThat(listing.toString()).doesNotContain("학교","acceptedTexts");
        var audio = http.perform(bearer(get(publicPath+"/audio").param("version","4"),"listening-student"))
                .andExpect(status().isOk()).andReturn().getResponse();
        assertThat(audio.getContentType()).isEqualTo("audio/wav");
        assertThat(audio.getContentAsByteArray()).isEqualTo(wave);
        String attempt = json.writeValueAsString(Map.of("eventId",UUID.randomUUID(),"version",4,"text","학교에  갑니다."));
        var feedback = read(body(post(publicPath+"/attempts"),attempt),"listening-student",200);
        assertThat(feedback.path("correct").asBoolean()).isTrue();
        jdbc.sql("UPDATE exercises SET audio_bytes=NULL,audio_type=NULL WHERE id=:id").param("id",UUID.fromString(id)).update();
        read(get(publicPath+"/audio").param("version","4"),"listening-student",503);
        String withoutAudio = json.writeValueAsString(Map.of("eventId",UUID.randomUUID(),"version",4,"text","학교에 가요"));
        read(body(post(publicPath+"/attempts"),withoutAudio),"listening-student",503);
        var available = read(get("/api/v1/exercises").param("skill","LISTENING"),"listening-student",200);
        var bundled = available.findValuesAsText("audioCredit");
        assertThat(bundled).filteredOn("HappyMidnight · Wikimedia Commons · CC BY-SA 4.0"::equals).hasSize(2);
        String sample = "/api/v1/exercises/51200000-0000-4000-8000-000000000005";
        var bytes = http.perform(bearer(get(sample+"/audio").param("version","2"),"listening-student"))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsByteArray();
        assertThat(bytes).startsWith("RIFF".getBytes(StandardCharsets.US_ASCII)).hasSizeGreaterThan(40000);
        String greeting = json.writeValueAsString(Map.of("eventId",UUID.randomUUID(),"version",2,"text","안녕하세요!"));
        assertThat(read(body(post(sample+"/attempts"),greeting),"listening-student",200).path("correct").asBoolean()).isTrue();
    }

    @Test
    void dashboardCountsDistinctActivityAndRanksGoalDaysAboveRawTime() throws Exception {
        String admin = sync("staff");
        String consistent = sync("alice");
        String longer = sync("bob");
        token("dashboard-editor", true);
        role(admin, "ADMIN");
        role(sync("dashboard-editor"), "CONTENT_MANAGER");
        String dashboard = "/api/v1/admin/dashboard";
        read(get(dashboard), "alice", 403);
        read(get(dashboard), "dashboard-editor", 403);
        http.perform(get(dashboard)).andExpect(status().isUnauthorized());
        read(get(dashboard).param("days", "2"), "staff", 400);

        jdbc.sql("UPDATE user_settings SET daily_minutes_goal=1 WHERE user_id=:id")
                .param("id", UUID.fromString(consistent)).update();
        var zone = ZoneId.of("Asia/Ho_Chi_Minh");
        var today = LocalDate.now(zone);
        var first = today.minusDays(3);
        var second = today.minusDays(2);
        reviewForDashboard("alice", first, zone, 60_000, 60_000);
        reviewForDashboard("bob", first, zone, 300_000);
        jdbc.sql("""
                INSERT INTO writing_attempts(id,user_id,text_ko,character_count,completed_at)
                VALUES (:id,:owner,'안녕',2,:at)
                """).param("id", UUID.randomUUID()).param("owner", UUID.fromString(longer))
                .param("at", second.atStartOfDay(zone).toOffsetDateTime())
                .update();

        var report = read(get(dashboard).param("size", "100"), "staff", 200);
        assertThat(report.path("timezone").asText()).isEqualTo(zone.getId());
        assertThat(report.path("days").size()).isEqualTo(7);
        assertThat(report.path("days").get(3).path("date").asText()).isEqualTo(first.toString());
        assertThat(report.path("days").get(3).path("activeLearners").asInt()).isEqualTo(2);
        assertThat(report.path("days").get(3).path("learnersMeetingGoal").asInt()).isEqualTo(1);
        assertThat(report.path("days").get(4).path("submissions").asInt()).isEqualTo(1);
        assertThat(report.path("days").get(4).path("studySeconds").asInt()).isEqualTo(60);
        var ranking = report.path("ranking").path("items");
        var ids = ranking.findValuesAsText("id");
        assertThat(ids).containsSubsequence(consistent, longer);
        var consistentRow = ranking.get(ids.indexOf(consistent));
        assertThat(consistentRow.path("goalDays").asInt()).isEqualTo(2);
        assertThat(consistentRow.path("studySeconds").asInt()).isEqualTo(120);
        var longerRow = ranking.get(ids.indexOf(longer));
        assertThat(longerRow.path("goalDays").asInt()).isZero();
        assertThat(longerRow.path("activeDays").asInt()).isEqualTo(2);
        assertThat(longerRow.path("studySeconds").asInt()).isEqualTo(300);
        assertThat(longerRow.path("submissions").asInt()).isEqualTo(1);

        var secondPage = read(get(dashboard).param("page", "1").param("size", "1"), "staff", 200);
        assertThat(secondPage.path("ranking").path("items").get(0).path("id").asText()).isEqualTo(ids.get(1));
        var current = read(get(dashboard).param("days", "1"), "staff", 200);
        assertThat(current.path("ranking").path("items").findValuesAsText("id")).doesNotContain(consistent, longer);
    }

    private void reviewForDashboard(String learner, LocalDate first, ZoneId zone, int... durations) throws Exception {
        String deck = createDeck("/api/v1/decks", learner, "FREE");
        for (int index = 0; index < durations.length; index++) {
            read(body(post(deck + "/cards"), """
                    {"direction":"KO_VI","front":"한글 %d","back":"Chữ Hàn"}
                    """.formatted(index)), learner, 201);
        }
        var session = read(body(post("/api/v1/study-sessions"), json.writeValueAsString(Map.of(
                "deckId", deck.substring(deck.lastIndexOf('/') + 1)))), learner, 200);
        for (int index = 0; index < durations.length; index++) {
            UUID event = UUID.randomUUID();
            var card = session.path("pending").get(index);
            read(body(post("/api/v1/reviews"), json.writeValueAsString(Map.of("eventId", event,
                    "sessionId", session.path("id").asText(), "cardId", card.path("cardId").asText(),
                    "rating", "GOOD", "baseVersion", 0))), learner, 200);
            jdbc.sql("UPDATE review_logs SET reviewed_at=:at, duration_ms=:duration WHERE event_id=:event")
                    .param("event", event).param("at", first.plusDays(index).atStartOfDay(zone).toOffsetDateTime())
                    .param("duration", durations[index])
                    .update();
        }
    }

    @Test
    void weeklySnapshotIsUniqueAndSubmissionKeepsAnOwnedMistakeOnce() throws Exception {
        token("quiz-learner",true);
        token("quiz-other",true);
        sync("quiz-learner");
        sync("quiz-other");
        String user = "quiz-learner";
        String weekly = "/api/v1/quizzes/weekly";
        assertThat(read(get(weekly),user,200).path("status").asText()).isEqualTo("NOT_ENOUGH");
        String deck = createDeck("/api/v1/decks",user,"FREE");
        String deckId = deck.substring(deck.lastIndexOf('/')+1);
        for (var word : Map.of("학교","Trường","물","Nước").entrySet()) {
            read(body(post(deck+"/cards"),json.writeValueAsString(Map.of("direction","KO_VI","front",word.getKey(),"back",word.getValue()))),user,201);
        }
        var session = read(body(post("/api/v1/study-sessions"),json.writeValueAsString(Map.of("deckId",deckId))),user,200);
        for (var card : session.path("pending")) {
            read(body(post("/api/v1/reviews"),json.writeValueAsString(Map.of("eventId",UUID.randomUUID(),
                    "sessionId",session.path("id").asText(),"cardId",card.path("cardId").asText(),
                    "rating","GOOD","baseVersion",0,"durationMs",100))),user,200);
        }
        var mini = read(post(weekly),user,200);
        assertThat(mini.path("status").asText()).isEqualTo("MINI");
        String quiz = mini.path("id").asText();
        assertThat(read(post(weekly),user,200).path("id").asText()).isEqualTo(quiz);
        String startPath = "/api/v1/quizzes/"+quiz+"/attempts";
        var started = read(post(startPath),user,200);
        assertThat(read(post(startPath),user,200)).isEqualTo(started);
        assertThat(started.path("questions").size()).isEqualTo(2);
        assertThat(started.path("questions").toString()).doesNotContain("학교","correctOption","expected");
        String path = "/api/v1/quiz-attempts/"+started.path("id").asText();
        read(get(path),"quiz-other",404);
        read(post(startPath),"quiz-other",404);
        var answers = new java.util.HashMap<String,String>();
        for (var question : started.path("questions")) {
            answers.put(question.path("id").asText(),question.path("prompt").asText().equals("Trường") ? "학교" : "바다");
        }
        String payload = json.writeValueAsString(Map.of("answers",answers));
        var graded = read(body(post(path+"/submit"),payload),user,200);
        assertThat(graded.path("report").path("score").asInt()).isEqualTo(1);
        assertThat(read(body(post(path+"/submit"),payload),user,200)).isEqualTo(graded);
        read(body(post(path+"/submit"),payload.replace("바다","물")),user,409);
        assertThat(read(get("/api/v1/quiz-mistakes"),user,200).path("total").asInt()).isEqualTo(1);
        assertThat(read(get("/api/v1/quiz-mistakes"),"quiz-other",200).path("total").asInt()).isZero();
    }

    private static byte[] waveFixture() {
        int frames = 8000;
        var bytes = java.nio.ByteBuffer.allocate(44+2*frames).order(java.nio.ByteOrder.LITTLE_ENDIAN);
        bytes.put("RIFF".getBytes(StandardCharsets.US_ASCII)).putInt(36+2*frames);
        bytes.put("WAVEfmt ".getBytes(StandardCharsets.US_ASCII)).putInt(16).putShort((short)1).putShort((short)1);
        bytes.putInt(8000).putInt(16000).putShort((short)2).putShort((short)16);
        bytes.put("data".getBytes(StandardCharsets.US_ASCII)).putInt(2*frames);
        return bytes.array();
    }

    @Test
    void mockPurchaseGrantsDeckAccessAndRefundRevokesReviewAndQuiz() throws Exception {
        String buyer="m6-buyer", other="m6-other", admin="m6-admin", manager="m6-manager";
        for (String label : List.of(buyer,other,admin,manager)) { token(label,true); sync(label); }
        role(sync(admin),"ADMIN");
        role(sync(manager),"CONTENT_MANAGER");
        String deck="65000000-0000-4000-8000-000000000001";
        String path="/api/v1/decks/"+deck;
        read(get("/api/v1/admin/commerce/revenue"),manager,403);
        assertThat(read(get(path+"/cards"),buyer,200).size()).isEqualTo(1);
        String product=createPremiumProduct(admin,deck,12000);
        UUID requestId=UUID.randomUUID();
        String purchase=json.writeValueAsString(Map.of("requestId",requestId,"productId",product));
        var order=read(body(post("/api/v1/orders"),purchase),buyer,200);
        String orderId=order.path("id").asText();
        assertThat(order.path("status").asText()).isEqualTo("PENDING");
        assertThat(order.path("amountMinor").asLong()).isEqualTo(12000);
        assertThat(read(body(post("/api/v1/orders"),purchase),buyer,200).path("id").asText()).isEqualTo(orderId);
        assertThat(read(body(post("/api/v1/orders"),json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),"productId",product))),
                buyer,200).path("id").asText()).isEqualTo(orderId);
        read(get("/api/v1/orders/"+orderId),other,404);
        String mock="/api/v1/payments/mock/orders/"+orderId;
        read(body(post(mock),"{\"outcome\":\"PAID\"}"),other,404);
        String verify=json.writeValueAsString(Map.of("orderId",orderId));
        assertThat(read(body(post("/api/v1/payments/verify"),verify),buyer,200).path("status").asText()).isEqualTo("PENDING");
        read(get("/api/v1/review/queue").param("deckId",deck),buyer,404);
        String quizDraft=json.writeValueAsString(Map.of("deckId",deck,"count",2));
        read(body(post("/api/v1/ai/quiz-drafts"),quizDraft),buyer,404);

        var paid=read(body(post(mock),"{\"outcome\":\"PAID\"}"),buyer,200);
        assertThat(paid.path("status").asText()).isEqualTo("PAID");
        assertThat(read(body(post(mock),"{\"outcome\":\"PAID\"}"),buyer,200)).isEqualTo(paid);
        assertThat(read(post("/api/v1/payments/restore"),buyer,200).path("active").asInt()).isEqualTo(1);
        assertThat(read(get("/api/v1/me/entitlements"),buyer,200).path("total").asInt()).isEqualTo(1);
        assertThat(read(get(path),buyer,200).path("purchased").asBoolean()).isTrue();
        assertThat(read(get(path+"/cards"),buyer,200).size()).isEqualTo(4);
        assertThat(read(get(path+"/cards"),other,200).size()).isEqualTo(1);
        assertThat(read(get("/api/v1/decks"),buyer,200).path("total").asInt()).isEqualTo(1);
        assertThat(read(get("/api/v1/writing/templates").param("deckId",deck),buyer,200).path("texts").size()).isEqualTo(4);
        read(body(post("/api/v1/ai/quiz-drafts"),quizDraft),buyer,200);
        read(post(path+"/copy"),buyer,403);

        String input=json.writeValueAsString(Map.of("deckId",deck));
        var study=read(body(post("/api/v1/study-sessions"),input),buyer,200);
        String sessionId=study.path("id").asText();
        for (int i=0; i<2; i++) {
            var card=study.path("pending").get(i);
            read(body(post("/api/v1/reviews"),json.writeValueAsString(Map.of("eventId",UUID.randomUUID(),
                    "sessionId",sessionId,"cardId",card.path("cardId").asText(),"rating","GOOD","baseVersion",0,"durationMs",100))),buyer,200);
        }
        var quiz=read(post("/api/v1/quizzes/weekly"),buyer,200);
        assertThat(quiz.path("count").asInt()).isEqualTo(2);
        var quizAttempt=read(post("/api/v1/quizzes/"+quiz.path("id").asText()+"/attempts"),buyer,200);
        String quizPath="/api/v1/quiz-attempts/"+quizAttempt.path("id").asText();
        var wrong=new java.util.HashMap<String,String>();
        quizAttempt.path("questions").forEach(item -> wrong.put(item.path("id").asText(),"모르겠어요"));
        read(body(post(quizPath+"/submit"),json.writeValueAsString(Map.of("answers",wrong))),buyer,200);
        assertThat(read(get("/api/v1/quiz-mistakes"),buyer,200).path("total").asInt()).isEqualTo(2);
        String refund="/api/v1/admin/commerce/mock/orders/"+orderId+"/refund";
        read(post(refund),manager,403);
        var refunded=read(post(refund),admin,200);
        assertThat(refunded.path("status").asText()).isEqualTo("REFUNDED");
        assertThat(read(post(refund),admin,200)).isEqualTo(refunded);
        assertThat(read(post("/api/v1/payments/restore"),buyer,200).path("active").asInt()).isZero();
        assertThat(read(get("/api/v1/me/entitlements"),buyer,200).path("items").get(0).path("status").asText()).isEqualTo("REVOKED");
        assertThat(read(get(path+"/cards"),buyer,200).size()).isEqualTo(1);
        assertThat(read(get("/api/v1/study-sessions/"+sessionId),buyer,200).path("pending").isEmpty()).isTrue();
        assertThat(read(get("/api/v1/quizzes/weekly"),buyer,200).path("status").asText()).isEqualTo("ACCESS_CHANGED");
        read(get(quizPath),buyer,403);
        assertThat(read(get("/api/v1/quiz-mistakes"),buyer,200).path("total").asInt()).isZero();
        read(get("/api/v1/writing/templates").param("deckId",deck),buyer,404);
        var totals=read(get("/api/v1/admin/commerce/revenue"),admin,200);
        assertThat(totals.findValuesAsText("provider")).contains("FAKE_DEMO");
        assertThat(totals.get(0).path("grossMinor").asLong()).isGreaterThanOrEqualTo(12000);
        assertThat(totals.get(0).path("refundedMinor").asLong()).isGreaterThanOrEqualTo(12000);
        assertThat(jdbc.sql("SELECT count(*) FROM payments WHERE order_id=:id").param("id",UUID.fromString(orderId))
                .query(Integer.class).single()).isEqualTo(1);
    }

    @Test
    void signedPaymentEventsRejectReplayAcrossOrdersAndValidateProviderAmount() throws Exception {
        String buyer="m6-events", admin="m6-events-admin";
        token(buyer,true); token(admin,true);
        sync(buyer); role(sync(admin),"ADMIN");
        String newDeck=createDeck("/api/v1/admin/decks",admin,"PAID");
        read(body(post(newDeck+"/cards"),"""
                {"direction":"KO_VI","front":"친구","back":"Bạn","preview":true}
                """),admin,201);
        read(body(patch(newDeck+"/publication"),"{\"status\":\"PUBLISHED\"}"),admin,200);
        String product=createPremiumProduct(admin,newDeck.substring(newDeck.lastIndexOf('/')+1),27000);
        String purchase=json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),"productId",product));
        var order=read(body(post("/api/v1/orders"),purchase),buyer,200);
        String id=order.path("id").asText();
        String event=UUID.randomUUID().toString();
        String payload=json.writeValueAsString(Map.of("eventId",event,"orderId",id));
        String hook="/api/v1/webhooks/payments/mock";
        read(body(post(hook),payload),buyer,401);
        String now=Long.toString(java.time.Instant.now().getEpochSecond());
        String old=Long.toString(java.time.Instant.now().minusSeconds(500).getEpochSecond());
        http.perform(body(post(hook),payload).header("X-Payment-Timestamp",old)
                .header("X-Payment-Signature",paymentSignature(old,payload))).andExpect(status().isUnauthorized());
        http.perform(body(post(hook),payload).header("X-Payment-Timestamp",now)
                .header("X-Payment-Signature","00".repeat(32))).andExpect(status().isUnauthorized());

        jdbc.sql("UPDATE mock_checkouts SET status='PAID',amount_minor=1 WHERE order_id=:id")
                .param("id",UUID.fromString(id)).update();
        http.perform(body(post(hook),payload).header("X-Payment-Timestamp",now)
                .header("X-Payment-Signature",paymentSignature(now,payload))).andExpect(status().isConflict());
        assertThat(read(get("/api/v1/me/entitlements"),buyer,200).path("total").asInt()).isZero();
        jdbc.sql("UPDATE mock_checkouts SET amount_minor=27000 WHERE order_id=:id").param("id",UUID.fromString(id)).update();
        for (int repeat=0; repeat<2; repeat++) {
            http.perform(body(post(hook),payload).header("X-Payment-Timestamp",now)
                    .header("X-Payment-Signature",paymentSignature(now,payload))).andExpect(status().isOk());
        }
        assertThat(read(get("/api/v1/me/entitlements"),buyer,200).path("total").asInt()).isEqualTo(1);
        assertThat(jdbc.sql("SELECT count(*) FROM payment_events WHERE provider_event_id=:event").param("event",event)
                .query(Integer.class).single()).isEqualTo(1);
        String other=read(body(post("/api/v1/orders"),json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),
                "productId",forceNewProduct(admin)))),buyer,200).path("id").asText();
        String replaced=json.writeValueAsString(Map.of("eventId",event,"orderId",other));
        http.perform(body(post(hook),replaced).header("X-Payment-Timestamp",now)
                .header("X-Payment-Signature",paymentSignature(now,replaced))).andExpect(status().isConflict());
        jdbc.sql("UPDATE mock_checkouts SET expires_at=now()-interval '1 minute' WHERE order_id=:id")
                .param("id",UUID.fromString(other)).update();
        assertThat(read(body(post("/api/v1/payments/verify"),json.writeValueAsString(Map.of("orderId",other))),buyer,200)
                .path("status").asText()).isEqualTo("EXPIRED");
    }

    private String forceNewProduct(String admin) throws Exception {
        String deck=createDeck("/api/v1/admin/decks",admin,"PAID");
        read(body(post(deck+"/cards"),"{\"direction\":\"KO_VI\",\"front\":\"책\",\"back\":\"Sách\"}"),admin,201);
        read(body(patch(deck+"/publication"),"{\"status\":\"PUBLISHED\"}"),admin,200);
        return createPremiumProduct(admin,deck.substring(deck.lastIndexOf('/')+1),32000);
    }

    private String createPremiumProduct(String admin,String deck,long price) throws Exception {
        var payload=json.writeValueAsString(Map.of("deckId",deck,"name","Sản phẩm kiểm thử","priceMinor",price,
                "currency","VND","active",true));
        return read(body(post("/api/v1/admin/products"),payload),admin,200).path("id").asText();
    }

    private static String paymentSignature(String timestamp,String body) throws Exception {
        var mac=javax.crypto.Mac.getInstance("HmacSHA256");
        mac.init(new javax.crypto.spec.SecretKeySpec("local-test-webhook-key-for-m6-suite".getBytes(StandardCharsets.UTF_8),"HmacSHA256"));
        return java.util.HexFormat.of().formatHex(mac.doFinal((timestamp+"."+body).getBytes(StandardCharsets.UTF_8)));
    }

    @Test
    void storiesProtectDraftAudioAndKeepReadingProgressPrivate() throws Exception {
        String reader = "story-reader", other = "story-other", editor = "story-editor", admin = "story-admin";
        for (String label : List.of(reader,other,editor,admin)) { token(label,true); sync(label); }
        role(sync(editor),"CONTENT_MANAGER");
        role(sync(admin),"ADMIN");
        String adminPath = "/api/v1/admin/practice-materials";
        read(get(adminPath).param("kind","STORY"),reader,403);
        var created = read(body(post(adminPath),"""
                {"kind":"STORY","title":"Truyện thử","level":"BEGINNER","topic":"Sinh hoạt","source":"Tự biên soạn",
                 "paragraphs":[{"sentences":[{"korean":"책을 읽어요.","vietnamese":"Tôi đọc sách."}],
                 "words":[{"korean":"책","vietnamese":"sách"}]}],
                 "questions":[{"skill":"READING","prompt":"Nhân vật làm gì?","options":["Đọc sách","Nấu cơm"],
                 "correctIndex":0,"explanation":"책을 읽어요 là đọc sách."}]}
                """),editor,200).path("material");
        String id = created.path("summary").path("id").asText();
        String story = "/api/v1/stories/" + id;
        String item = adminPath + "/" + id;
        read(get(story),reader,404);
        read(get(story+"/audio").param("version","1"),reader,404);
        read(body(patch(item+"/status"),"{\"status\":\"PUBLISHED\",\"version\":1}"),editor,403);
        byte[] wav;
        try (var stream = new org.springframework.core.io.ClassPathResource("phase4/listen-01.wav").getInputStream()) {
            wav = stream.readAllBytes();
        }
        read(multipart(item+"/audio").file(new MockMultipartFile("file","sample.wav","audio/wav",wav))
                .param("version","1"),editor,200);
        read(body(patch(item+"/status"),"{\"status\":\"IN_REVIEW\",\"version\":2}"),editor,200);
        read(body(patch(item+"/status"),"{\"status\":\"PUBLISHED\",\"version\":3}"),admin,200);
        var published = read(get(story),reader,200);
        assertThat(published.toString()).doesNotContain("correctIndex","explanation");
        assertThat(published.path("audioAvailable").asBoolean()).isTrue();
        byte[] delivered = http.perform(bearer(get(story+"/audio").param("version","4"),reader))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsByteArray();
        assertThat(delivered).isEqualTo(wav);
        read(body(put(story+"/progress"),"{\"version\":3,\"paragraphsRead\":1}"),reader,409);
        var progress = read(body(put(story+"/progress"),"{\"version\":4,\"paragraphsRead\":1}"),reader,200);
        assertThat(progress.path("complete").asBoolean()).isTrue();
        assertThat(read(get(story),other,200).path("summary").path("paragraphsRead").asInt()).isZero();
        String deck = createDeck("/api/v1/decks",reader,"FREE");
        String wordRequest = """
                {"version":4,"paragraph":0,"word":0,"deckId":"%s"}
                """.formatted(deck.substring(deck.lastIndexOf('/')+1));
        var saved = read(body(post(story+"/words"),wordRequest),reader,200);
        assertThat(read(body(post(story+"/words"),wordRequest),reader,200)).isEqualTo(saved);
        assertThat(read(get(deck+"/cards"),reader,200).size()).isEqualTo(1);
        read(body(post(story+"/words"),wordRequest),other,404);
        read(body(patch(item+"/status"),"{\"status\":\"ARCHIVED\",\"version\":4}"),admin,200);
        read(get(story),reader,404);
        read(get(story+"/audio").param("version","4"),reader,404);
    }

    @Test
    void topikKeepsAnswersPrivateAndGradesSavedChoicesAtDeadline() throws Exception {
        String reader = "topik-reader", other = "topik-other";
        for (String label : List.of(reader,other)) { token(label,true); sync(label); }
        var catalog = read(get("/api/v1/topik/exams").param("band","1"),reader,200);
        assertThat(catalog.path("total").asInt()).isOne();
        String exam = "/api/v1/topik/exams/" + catalog.path("items").get(0).path("id").asText();
        assertThat(read(get(exam),reader,200).toString()).doesNotContain("correctIndex");
        var created = read(post(exam+"/attempts"),reader,200);
        String id = created.path("id").asText();
        String attempt = "/api/v1/practice-attempts/" + id;
        assertThat(created.path("remainingSeconds").asLong()).isBetween(1L,480L);
        assertThat(created.toString()).doesNotContain("correctIndex","explanation");
        assertThat(read(post(exam+"/attempts"),reader,200).path("id").asText()).isEqualTo(id);
        read(get(attempt),other,404);
        read(body(put(attempt+"/answer"),"{\"question\":0,\"option\":0}"),reader,200);
        jdbc.sql("""
                UPDATE practice_attempts SET started_at=now()-interval '9 minutes',expires_at=now()-interval '1 minute'
                WHERE id=:id
                """).param("id",UUID.fromString(id)).update();
        var result = read(body(put(attempt+"/answer"),"{\"question\":1,\"option\":1}"),reader,200);
        assertThat(result.path("answers").size()).isOne();
        assertThat(result.path("report").path("score").asInt()).isOne();
        assertThat(result.path("report").path("total").asInt()).isEqualTo(6);
        assertThat(result.path("report").path("skills").size()).isEqualTo(3);
        assertThat(read(post(attempt+"/submit"),reader,200).path("report")).isEqualTo(result.path("report"));
        assertThat(read(get(exam),reader,200).path("history").get(0).path("score").asInt()).isOne();
    }

    @Test
    void offlinePacksKeepOwnerScopeAndResolveConflictsWithoutDoubleReview() throws Exception {
        String owner="offline-owner", other="offline-other";
        token(owner,true); token(other,true); sync(owner); sync(other);
        String deck=createDeck("/api/v1/decks",owner,"FREE");
        read(body(post(deck+"/cards"),"""
                {"direction":"KO_VI","front":"우산","back":"Cái ô"}
                """),owner,201);
        String base="/api/v1/review/offline-packs";
        String selection=json.writeValueAsString(Map.of("deckId",deck.substring(deck.lastIndexOf('/')+1)));
        var one=read(body(post(base),selection),owner,200);
        var two=read(body(post(base),selection),owner,200);
        String pack=base+"/"+one.path("id").asText();
        assertThat(one.path("premium").asBoolean()).isFalse();
        assertThat(read(get(pack+"/status"),owner,200).path("expiresAt").asText()).isNotBlank();
        read(get(pack+"/status"),other,404);
        var card=one.path("cards").get(0);
        String rating=json.writeValueAsString(Map.of(
                "eventId",UUID.randomUUID(),"cardId",card.path("cardId").asText(),"rating","GOOD",
                "baseVersion",card.path("version").asInt(),"clientCreatedAt",one.path("issuedAt").asText()));
        read(body(post(pack+"/events"),rating),other,404);
        var saved=read(body(post(pack+"/events"),rating),owner,200);
        assertThat(read(body(post(pack+"/events"),rating),owner,200)).isEqualTo(saved);
        assertThat(read(body(post(base+"/"+two.path("id").asText()+"/events"),rating),owner,409)
                .path("code").asText()).isEqualTo("OFFLINE_REVIEW_CONFLICT");
        var staleEvent=json.readTree(rating).deepCopy();
        ((com.fasterxml.jackson.databind.node.ObjectNode) staleEvent).put("eventId",UUID.randomUUID().toString());
        read(body(post(base+"/"+two.path("id").asText()+"/events"),staleEvent.toString()),owner,409);
        assertThat(read(get("/api/v1/me/stats").param("period","DAY"),owner,200).path("todayReviewed").asInt()).isOne();
        read(body(post(deck+"/cards"),"""
                {"direction":"KO_VI","front":"도서관","back":"Thư viện"}
                """),owner,201);
        read(get(pack+"/status"),owner,409);
    }

    @Test
    void premiumOfflinePackRequiresPaymentAndRejectsWorkAfterRefund() throws Exception {
        String buyer="offline-buyer",admin="offline-admin";
        token(buyer,true); token(admin,true); sync(buyer); role(sync(admin),"ADMIN");
        String deck="65000000-0000-4000-8000-000000000101";
        String base="/api/v1/review/offline-packs";
        String selection=json.writeValueAsString(Map.of("deckId",deck));
        read(body(post(base),selection),buyer,404);
        String order=read(body(post("/api/v1/orders"),json.writeValueAsString(Map.of(
                "requestId",UUID.randomUUID(),"productId","65200000-0000-4000-8000-000000000101"))),buyer,200)
                .path("id").asText();
        read(body(post("/api/v1/payments/mock/orders/"+order),"{\"outcome\":\"PAID\"}"),buyer,200);
        var pack=read(body(post(base),selection),buyer,200);
        assertThat(pack.path("premium").asBoolean()).isTrue();
        assertThat(Duration.between(java.time.Instant.parse(pack.path("issuedAt").asText()),
                java.time.Instant.parse(pack.path("expiresAt").asText()))).isEqualTo(Duration.ofHours(24));
        read(get("/api/v1/decks/"+deck+"/vocabulary.pdf"),buyer,403);
        read(post("/api/v1/admin/commerce/mock/orders/"+order+"/refund"),admin,200);
        String path=base+"/"+pack.path("id").asText();
        read(get(path+"/status"),buyer,404);
        var card=pack.path("cards").get(0);
        read(body(post(path+"/events"),json.writeValueAsString(Map.of(
                "eventId",UUID.randomUUID(),"cardId",card.path("cardId").asText(),"rating","GOOD",
                "baseVersion",card.path("version").asInt(),"clientCreatedAt",pack.path("issuedAt").asText()))),buyer,404);
    }

    @Test
    void vocabularyFilesPreviewCsvAndExcelAndExportAuthorizedPdf() throws Exception {
        String learner="file-learner", other="file-other";
        token(learner,true); token(other,true); sync(learner); sync(other);
        String base="/api/v1/vocabulary-imports";
        var csv=new MockMultipartFile("file","tu.csv","text/csv",
                "\ufeffKO;VI\r\n우산;\"cái ô; dù\"\r\n".getBytes(StandardCharsets.UTF_8));
        var preview=read(multipart(base+"/preview").file(csv).param("separator","SEMICOLON"),learner,200);
        assertThat(preview.path("columns").get(0).asText()).isEqualTo("KO");
        assertThat(preview.path("rows").get(0).path("cells").get(1).asText()).isEqualTo("cái ô; dù");
        byte[] workbook;
        try (var xlsx=new org.apache.poi.xssf.usermodel.XSSFWorkbook(); var buffer=new java.io.ByteArrayOutputStream()) {
            xlsx.createSheet("Hướng dẫn");
            var sheet=xlsx.createSheet("Từ mới");
            var header=sheet.createRow(0);
            header.createCell(0).setCellValue("Nghĩa");
            header.createCell(1).setCellValue("Hangul");
            var row=sheet.createRow(1);
            row.createCell(0).setCellValue("Thư viện");
            row.createCell(1).setCellValue("도서관");
            xlsx.write(buffer);
            workbook=buffer.toByteArray();
        }
        var excel=read(multipart(base+"/preview").file(new MockMultipartFile("file","tu.xlsx",
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",workbook))
                .param("sheet","1"),learner,200);
        assertThat(excel.path("sheets").get(1).asText()).isEqualTo("Từ mới");
        assertThat(excel.path("rows").get(0).path("cells").get(1).asText()).isEqualTo("도서관");
        var mixed=read(body(post(base+"/check"),"""
                {"rows":[{"row":2,"korean":"우산","vietnamese":"cái ô"},
                         {"row":3,"korean":"우산","vietnamese":"cái ô"},
                         {"row":4,"korean":"abc","vietnamese":"sai"}]}
                """),learner,200);
        assertThat(mixed.findValuesAsText("status")).containsExactly("VALID","DUPLICATE","INVALID");
        var request=json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),
                "target",Map.of("newDeckTitle","Gói từ mới","reverse",false),
                "rows",List.of(Map.of("row",2,"korean","우산","vietnamese","cái ô"),
                               Map.of("row",3,"korean","도서관","vietnamese","Thư viện"))));
        var imported=read(body(post(base),request),learner,200);
        assertThat(read(body(post(base),request),learner,200)).isEqualTo(imported);
        String deck="/api/v1/decks/"+imported.path("deckId").asText();
        assertThat(read(get(deck+"/cards"),learner,200).size()).isEqualTo(2);
        http.perform(bearer(get(deck+"/vocabulary.pdf"),other)).andExpect(status().isNotFound());
        var response=http.perform(bearer(get(deck+"/vocabulary.pdf"),learner))
                .andExpect(status().isOk()).andReturn().getResponse();
        try (var pdf=org.apache.pdfbox.Loader.loadPDF(response.getContentAsByteArray())) {
            assertThat(new org.apache.pdfbox.text.PDFTextStripper().getText(pdf)).contains("우산","cái ô","도서관","thư viện");
        }
    }

    private int sendTutorStatus(String conversation) throws Exception {
        String turn=json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),"text","안녕하세요."));
        return http.perform(bearer(body(post(conversation + "/messages"),turn),"alice"))
                .andReturn().getResponse().getStatus();
    }

    private String createTutor(String label) throws Exception {
        String body=json.writeValueAsString(Map.of("title","Hội thoại","level","BEGINNER","scenario","RESTAURANT"));
        return "/api/v1/ai/conversations/" + read(body(post("/api/v1/ai/conversations"),body),label,201).path("id").asText();
    }

    private JsonNode waitForScan(String path,String expected) throws Exception {
        await().atMost(Duration.ofSeconds(8)).untilAsserted(() ->
                assertThat(read(get(path),"alice",200).path("status").asText()).isEqualTo(expected));
        return read(get(path),"alice",200);
    }

    private String createDeck(String collection, String label, String access) throws Exception {
        JsonNode deck = read(body(post(collection), """
                {"title":"Bộ từ thử nghiệm","level":"BEGINNER","accessType":"%s"}
                """.formatted(access)), label, 201);
        return collection + "/" + deck.path("id").asText();
    }

    private void role(String id, String role) {
        jdbc.sql("UPDATE users SET role=:role WHERE id=:id").param("id", UUID.fromString(id))
                .param("role", role).update();
    }

    private JsonNode read(MockHttpServletRequestBuilder request, String label, int expected) throws Exception {
        String contents = http.perform(bearer(request, label)).andExpect(status().is(expected))
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        return json.readTree(contents);
    }

    private static MockHttpServletRequestBuilder body(MockHttpServletRequestBuilder request, String contents) {
        return request.contentType("application/json").content(contents);
    }

    private String sync(String label) throws Exception {
        String result = http.perform(bearer(post("/api/v1/auth/sync"), label)).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return json.readTree(result).get("id").asText();
    }

    private void token(String label, boolean verified) throws Exception {
        FirebaseToken identity = mock(FirebaseToken.class);
        when(identity.getUid()).thenReturn(label + "-" + UUID.randomUUID());
        when(identity.getEmail()).thenReturn(label + "@example.test");
        when(identity.isEmailVerified()).thenReturn(verified);
        when(firebase.verifyIdToken(label, false)).thenReturn(identity);
        when(firebase.verifyIdToken(label, true)).thenReturn(identity);
    }

    private static MockHttpServletRequestBuilder access(String id, String body) {
        return patch("/api/v1/admin/users/" + id).contentType("application/json").content(body);
    }

    private static MockHttpServletRequestBuilder avatar(String id) {
        return put("/api/v1/me/avatar").contentType("application/json")
                .content(id == null ? "{\"mediaId\":null}" : "{\"mediaId\":\"" + id + "\"}");
    }

    private static MockHttpServletRequestBuilder bearer(MockHttpServletRequestBuilder request, String token) {
        return request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token);
    }

    private static java.nio.file.Path createTemporaryDirectory() {
        try {
            return Files.createTempDirectory("korean-learning-test-media-");
        } catch (java.io.IOException error) {
            throw new java.io.UncheckedIOException(error);
        }
    }
}
