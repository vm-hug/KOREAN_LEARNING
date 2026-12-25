package com.koreanlearning.learning;

import com.koreanlearning.common.ApiFailure;
import java.text.Normalizer;
import java.util.regex.Pattern;
import org.springframework.http.HttpStatus;

public record WordSuggestion(String surface, String lemma, String pos, String meaningVi,
                             String exampleKo, String exampleVi) {
    private static final Pattern HANGUL = Pattern.compile("\\p{IsHangul}");
    private static final String POS = "NOUN VERB ADJECTIVE ADVERB PARTICLE PRONOUN NUMERAL PHRASE OTHER";

    public String surfaceRomanization() {
        return HangulRomanization.syllables(surface);
    }

    public String romanization() {
        return lemma == null || lemma.isBlank() ? surfaceRomanization() : HangulRomanization.syllables(lemma);
    }

    public WordSuggestion checked() {
        String word = text(surface, 100, true);
        String base = text(lemma, 100, false);
        String category = text(pos, 20, true);
        if (!hasHangul(word) || (!base.isEmpty() && !hasHangul(base))
                || !(" " + POS + " ").contains(" " + category + " ") || category.contains(" ")) {
            throw invalid("Hãy kiểm tra chữ Hàn, nguyên thể và từ loại.");
        }
        String korean = text(exampleKo, 250, false);
        String vietnamese = text(exampleVi, 250, false);
        if (korean.isEmpty() != vietnamese.isEmpty() || (!korean.isEmpty() && !hasHangul(korean))) {
            throw invalid("Ví dụ cần cả câu tiếng Hàn và bản dịch.");
        }
        return new WordSuggestion(word, base.isEmpty() ? word : base, category,
                text(meaningVi, 240, true), korean, vietnamese);
    }

    public static String text(String raw, int max, boolean required) {
        String text = normalize(raw == null ? "" : raw).strip();
        if ((required && text.isEmpty()) || text.length() > max
                || text.codePoints().anyMatch(c -> (Character.isISOControl(c) && c != '\n' && c != '\t')
                || (c >= Character.MIN_SURROGATE && c <= Character.MAX_SURROGATE))) {
            throw invalid("Văn bản trống, quá dài hoặc có ký tự không hợp lệ.");
        }
        return text;
    }

    public static String normalize(String text) {
        return Normalizer.normalize(text.replace("\r\n", "\n").replace('\r', '\n'), Normalizer.Form.NFC);
    }

    public static boolean hasHangul(String text) {
        return HANGUL.matcher(text).find();
    }

    private static ApiFailure invalid(String message) {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_LEARNING_TEXT", message);
    }
}
