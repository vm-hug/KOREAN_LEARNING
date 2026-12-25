package com.koreanlearning.ai;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.learning.WordSuggestion;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;

final class DemoAiProvider implements AiProvider {
    private static final String SAMPLE = "학교에 갔어요.";
    private static final String RESTAURANT = "물 주세요.";
    private static final WordSuggestion SCHOOL = new WordSuggestion("학교", "학교", "NOUN", "trường học",
            SAMPLE, "Tôi đã đến trường.");
    private static final WordSuggestion SCHOOL_LOCATION = new WordSuggestion("학교에", "학교", "PHRASE",
            "đến trường", SAMPLE, "Tôi đã đến trường.");
    private static final WordSuggestion GO = new WordSuggestion("갔어요", "가다", "VERB", "đi",
            SAMPLE, "Tôi đã đến trường.");
    private static final WordSuggestion WATER = new WordSuggestion("물", "물", "NOUN", "nước",
            RESTAURANT, "Cho tôi nước với ạ.");
    private static final WordSuggestion PLEASE = new WordSuggestion("주세요", "주다", "VERB", "xin hãy cho",
            RESTAURANT, "Cho tôi nước với ạ.");
    private static final List<WordSuggestion> WORDS = List.of(SCHOOL, GO, WATER, PLEASE);
    private static final List<WordSuggestion> SELECTION_WORDS = List.of(SCHOOL, SCHOOL_LOCATION, GO, WATER, PLEASE);

    private final ObjectMapper json;

    DemoAiProvider(ObjectMapper json) {
        this.json = json;
    }

    @Override public String name() { return "demo"; }
    @Override public String model() { return "learning-fixtures-v1"; }

    @Override
    public Reply generate(Operation operation, JsonNode data, Image image) {
        Object output = switch (operation) {
            case OCR -> {
                if (image == null || !Arrays.equals(image.bytes(), sampleImage())) {
                    throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "DEMO_IMAGE_ONLY",
                            "Bản demo chỉ nhận ảnh mẫu. Bạn có thể dán câu mẫu hoặc bật Gemini cho ảnh khác.");
                }
                yield Map.of("text", SAMPLE);
            }
            case ANALYZE_TEXT -> analyze(data.path("text").asText());
            case SELECT_PHRASE -> {
                String surface = data.path("selection").asText();
                yield SELECTION_WORDS.stream().filter(word -> word.surface().equals(surface)).findFirst()
                        .orElseThrow(DemoAiProvider::unknownDemoText);
            }
            case SELECT_TERMS -> Map.of("tokens", tokens(data.path("selection").asText(), SELECTION_WORDS));
            case TUTOR_CHAT -> Map.of(
                    "reply", "Ví dụ mẫu: 물 주세요. (Cho tôi nước với ạ.) Dùng 주세요 sau danh từ để nhờ đưa một món đồ một cách lịch sự.",
                    "suggestions", List.of(WATER, PLEASE));
            case GENERATE_QUIZ -> quiz(data);
        };
        return new Reply(json.valueToTree(output), 0, 0);
    }

    static byte[] sampleImage() {
        try (var image = DemoAiProvider.class.getResourceAsStream("/phase3/ocr-sample.png")) {
            if (image == null) throw new IllegalStateException("Missing OCR fixture.");
            return image.readAllBytes();
        } catch (IOException error) {
            throw new IllegalStateException("Could not read OCR fixture.", error);
        }
    }

    private Object analyze(String text) {
        var translations = new ArrayList<String>();
        if (text.contains(SAMPLE)) translations.add("Tôi đã đến trường.");
        if (text.contains(RESTAURANT)) translations.add("Cho tôi nước với ạ.");
        if (translations.isEmpty()) throw unknownDemoText();
        return Map.of("translationVi", String.join("\n", translations), "tokens", tokens(text, WORDS));
    }

    private List<Map<String, Object>> tokens(String text, List<WordSuggestion> words) {
        List<Map<String, Object>> tokens = new ArrayList<>();
        for (var word : words) {
            int start = text.indexOf(word.surface());
            if (start >= 0) tokens.add(Map.of("word", word, "startOffset", start,
                    "endOffset", start + word.surface().length()));
        }
        return tokens;
    }

    private static ApiFailure unknownDemoText() {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "DEMO_TEXT_ONLY",
                "Bản demo hỗ trợ câu 학교에 갔어요. và 물 주세요. Bạn có thể bật Gemini để phân tích văn bản khác.");
    }

    private Object quiz(JsonNode data) {
        var cards = data.path("cards");
        var questions = new ArrayList<Map<String, Object>>();
        for (int i = 0; i < data.path("count").intValue() && i < cards.size(); i++) {
            var card = cards.get(i);
            String back = card.path("back").asText();
            var options = new ArrayList<String>();
            options.add(back);
            for (var candidate : cards) {
                String other = candidate.path("back").asText();
                if (!other.isBlank() && !options.contains(other)) options.add(other);
                if (options.size() == 4) break;
            }
            for (String other : List.of("사과", "친구", "cảm ơn", "bữa sáng", "xin lỗi")) {
                if (options.size() == 4) break;
                if (!options.contains(other)) options.add(other);
            }
            java.util.Collections.rotate(options, i % 4);
            questions.add(Map.of("prompt", "Chọn mặt còn lại của “" + card.path("front").asText() + "”",
                    "options", options, "correctIndex", options.indexOf(back), "explanationVi", "Mặt còn lại là " + back + "."));
        }
        return Map.of("questions", questions);
    }
}
