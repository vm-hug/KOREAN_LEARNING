package com.koreanlearning.ai;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.koreanlearning.learning.WordSuggestion;
import org.junit.jupiter.api.Test;

class ScanAnalysisTest {
    private final ObjectMapper json = new ObjectMapper();

    @Test
    void includesReadingsForTheScanTextAndTheSavedLemma() {
        var word = new WordSuggestion("먹으러", "먹다", "VERB", "để ăn", "", "").checked();
        assertThat(word.surfaceRomanization()).isEqualTo("meo-geu-reo");
        assertThat(word.romanization()).isEqualTo("meok-da");
        assertThat(new WordSuggestion("새로 생긴 식당", "", "PHRASE", "nhà hàng mới mở", "", "")
                .romanization()).isEqualTo("sae-ro saeng-gin sik-dang");
        assertThat(new WordSuggestion("같이", "", "ADVERB", "cùng nhau", "", "")
                .romanization()).isEqualTo("ga-chi");
        var good = new WordSuggestion("좋네요", "좋다", "ADJECTIVE", "tốt", "", "");
        assertThat(good.surfaceRomanization()).isEqualTo("jon-ne-yo");
        assertThat(good.romanization()).isEqualTo("jo-ta");
    }

    @Test
    void keepsTranslationAndValidSuggestionsWhenProviderMisplacesOrOverproducesCandidates() {
        String text = "밥을 먹어요.\n밥을 준비하고 학교에 가요.";
        var reply = json.createObjectNode().put("translationVi", "Ăn cơm. Chuẩn bị cơm rồi đi đến trường.");
        var candidates = reply.putArray("tokens");
        candidates.add(token("밥", "NOUN", 2, 3));
        candidates.add(token("학교", "NOUN", 1, 3));
        candidates.add(token("먹어요", "UNKNOWN", 3, 6));
        int secondRice = text.lastIndexOf("밥");
        candidates.add(token("밥", "NOUN", secondRice, secondRice + 1));
        for (int index = 0; index < 13; index++) {
            candidates.add(token("학교", "NOUN", 1, 3));
        }

        var analysis = AiService.parseAnalysis(reply, text, "gemini", "test-model");

        assertThat(analysis.translationVi()).isEqualTo(reply.path("translationVi").asText());
        assertThat(analysis.tokens()).extracting(token -> token.word().surface()).containsExactly("밥", "학교");
        assertThat(analysis.tokens()).extracting(AiService.Token::startOffset)
                .containsExactly(secondRice, text.indexOf("학교"));
        assertThat(analysis.tokens()).allSatisfy(token ->
                assertThat(text.substring(token.startOffset(), token.endOffset())).isEqualTo(token.word().surface()));
    }

    @Test
    void keepsTranslationWhenSuggestionsAreMissing() {
        var reply = json.createObjectNode().put("translationVi", "Tôi đi đến trường.");

        var analysis = AiService.parseAnalysis(reply, "학교에 가요.", "gemini", "test-model");

        assertThat(analysis.translationVi()).isEqualTo("Tôi đi đến trường.");
        assertThat(analysis.tokens()).isEmpty();
    }

    private ObjectNode token(String surface, String pos, int start, int end) {
        var token = json.createObjectNode().put("startOffset", start).put("endOffset", end);
        token.putObject("word").put("surface", surface).put("lemma", surface).put("pos", pos)
                .put("meaningVi", "Từ vựng").put("exampleKo", "").put("exampleVi", "");
        return token;
    }
}
