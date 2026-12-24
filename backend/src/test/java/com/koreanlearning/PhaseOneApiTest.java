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
        assertThat(candidates.get(1).path("word").path("lemma").asText()).isEqualTo("가다");
        var selection = Map.of("revision",2,"startOffset",3,"endOffset",6);
        var phrase = read(body(post(scan + "/candidates"),json.writeValueAsString(selection)),"alice",200);
        assertThat(phrase.path("word").path("surface").asText()).isEqualTo("학교에");
        assertThat(read(body(post(scan + "/candidates"),json.writeValueAsString(selection)),"alice",200)
                .path("id")).isEqualTo(phrase.path("id"));

        String save=json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),"revision",2,
                "candidateIds",List.of(candidates.get(0).path("id").asText(),candidates.get(1).path("id").asText()),
                "target",Map.of("newDeckTitle","Từ bản quét")));
        var saved=read(body(post(scan + "/save"),save),"alice",200);
        assertThat(read(body(post(scan + "/save"),save),"alice",200)).isEqualTo(saved);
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
