package com.koreanlearning.ai;

import static com.koreanlearning.ai.AiProvider.Operation.*;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.learning.WordSuggestion;
import java.math.BigDecimal;
import java.time.Clock;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class AiService {
    public record Token(WordSuggestion word, int startOffset, int endOffset) {}
    public record Analysis(String translationVi, List<Token> tokens, String provider, String model) {}
    public record TutorReply(String reply, List<WordSuggestion> suggestions, String provider, String model) {}
    public record TutorLine(String role, String body) {}
    public record QuizCard(String front, String back) {}
    public record QuizQuestion(String prompt, List<String> options, int correctIndex, String explanationVi) {}
    public record QuizDraft(List<QuizQuestion> questions, String provider, String model) {}
    public record Usage(String provider, String model, int ocrRemaining, int aiRemaining, boolean external) {}

    private static final int MAX_ANALYSIS_TOKENS = 12;

    private final AiProvider provider;
    private final ObjectMapper json;
    private final JdbcClient jdbc;
    private final TransactionTemplate transactions;
    private final Clock clock;
    private final int ocrLimit;
    private final int aiLimit;
    private final BigDecimal inputRate;
    private final BigDecimal outputRate;

    AiService(AiProvider provider, ObjectMapper json, JdbcClient jdbc, TransactionTemplate transactions, Clock clock,
              @Value("${app.phase3.daily-ocr-limit:10}") int ocrLimit,
              @Value("${app.phase3.daily-ai-limit:30}") int aiLimit,
              @Value("${app.phase3.input-usd-per-million:0}") BigDecimal inputRate,
              @Value("${app.phase3.output-usd-per-million:0}") BigDecimal outputRate) {
        this.provider = provider;
        this.json = json;
        this.jdbc = jdbc;
        this.transactions = transactions;
        this.clock = clock;
        this.ocrLimit = Math.max(0, ocrLimit);
        this.aiLimit = Math.max(0, aiLimit);
        this.inputRate = inputRate;
        this.outputRate = outputRate;
    }

    public Usage usage(UUID user) {
        return new Usage(provider.name(), provider.model(), remaining(user, "OCR", ocrLimit),
                remaining(user, "AI", aiLimit), external());
    }

    public boolean external() { return "gemini".equals(provider.name()); }

    private int remaining(UUID user, String key, int limit) {
        int used = jdbc.sql("SELECT used FROM ai_quota_counters WHERE user_id=:user AND quota_key=:key AND day=:day")
                .param("user",user).param("key",key).param("day", day()).query(Integer.class).optional().orElse(0);
        return Math.max(0, limit - used);
    }

    public String readImage(UUID user, UUID request, byte[] data, String mime, boolean consent) {
        return run(user, request, OCR, Map.of(), new AiProvider.Image(data, mime), consent, reply -> {
            String text = field(reply, "text", 6000, false);
            if (!WordSuggestion.hasHangul(text)) {
                throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "OCR_NO_HANGUL",
                        "Không thấy chữ Hàn rõ trong ảnh. Thử cắt sát vùng chữ hoặc nhập văn bản.");
            }
            return text;
        });
    }

    public byte[] sampleImage() { return DemoAiProvider.sampleImage(); }

    public Analysis analyze(UUID user, UUID request, String text, String level, boolean consent) {
        return run(user, request, ANALYZE_TEXT, Map.of("text",text,"level",level), null, consent,
                reply -> parseAnalysis(reply, text, provider.name(), provider.model()));
    }

    static Analysis parseAnalysis(JsonNode reply, String text, String provider, String model) {
        String translation = field(reply, "translationVi", 9000, true);
        return new Analysis(translation, analysisTokens(reply, text), provider, model);
    }

    private static List<Token> analysisTokens(JsonNode reply, String text) {
        var tokens = new ArrayList<Token>();
        var seen = new HashSet<String>();
        var candidates = reply.path("tokens");
        if (candidates.isArray()) {
            for (var candidate : candidates) {
                var token = analysisToken(candidate, text);
                if (token != null && seen.add(token.startOffset() + ":" + token.endOffset())) {
                    tokens.add(token);
                    if (tokens.size() == MAX_ANALYSIS_TOKENS) break;
                }
            }
        }
        tokens.sort(java.util.Comparator.comparingInt(Token::startOffset));
        return List.copyOf(tokens);
    }

    private static Token analysisToken(JsonNode item, String text) {
        try {
            var word = suggestion(item.path("word"));
            int start = index(item, "startOffset"), end = index(item, "endOffset");
            if (!validSpan(text, start, end, word.surface())) {
                // Repair a wrong offset only when the exact surface has a single match.
                start = text.indexOf(word.surface());
                end = start + word.surface().length();
                if (start != text.lastIndexOf(word.surface()) || !validSpan(text, start, end, word.surface())) {
                    return null;
                }
            }
            return new Token(word, start, end);
        } catch (ApiFailure error) {
            if (error.code().equals("AI_INVALID_RESPONSE") || error.code().equals("INVALID_LEARNING_TEXT")) {
                return null;
            }
            throw error;
        }
    }

    public WordSuggestion selection(UUID user, UUID request, String text, String surface, String level, boolean consent) {
        return run(user, request, SELECT_PHRASE, Map.of("text",text,"selection",surface,"level",level), null, consent, reply -> {
            var suggestion = suggestion(reply);
            if (!surface.equals(suggestion.surface())) throw AiProblems.invalidResponse();
            return suggestion;
        });
    }

    public List<Token> selectionTerms(UUID user, UUID request, String text, String surface, String level, boolean consent) {
        return run(user, request, SELECT_TERMS, Map.of("text",text,"selection",surface,"level",level), null, consent,
                reply -> analysisTokens(reply, surface));
    }

    public TutorReply tutor(UUID user, UUID request, String level, String scenario, List<TutorLine> history, boolean consent) {
        return run(user, request, TUTOR_CHAT, Map.of("level",level,"scenario",scenario,"conversation",history), null, consent, reply -> {
            var words = new ArrayList<WordSuggestion>();
            for (var item : array(reply,"suggestions",4)) words.add(suggestion(item));
            return new TutorReply(field(reply,"reply",3000,true),List.copyOf(words),provider.name(),provider.model());
        });
    }

    public QuizDraft quiz(UUID user, UUID request, List<QuizCard> cards, int count, boolean consent) {
        return run(user, request, GENERATE_QUIZ, Map.of("cards",cards,"count",count), null, consent, reply -> {
            var questions = new ArrayList<QuizQuestion>();
            var prompts = new HashSet<String>();
            for (var item : array(reply,"questions",count)) {
                String prompt = field(item,"prompt",300,true);
                var options = new ArrayList<String>();
                for (var option : array(item,"options",4)) {
                    if (!option.isTextual()) throw AiProblems.invalidResponse();
                    options.add(WordSuggestion.text(option.asText(),250,true));
                }
                int correct = index(item,"correctIndex");
                if (options.size() != 4 || new HashSet<>(options).size() != 4 || correct >= 4 || !prompts.add(prompt)) {
                    throw AiProblems.invalidResponse();
                }
                questions.add(new QuizQuestion(prompt,List.copyOf(options),correct,field(item,"explanationVi",400,true)));
            }
            if (questions.size() != count) throw AiProblems.invalidResponse();
            return new QuizDraft(List.copyOf(questions),provider.name(),provider.model());
        });
    }

    public void requireConsent(boolean consent) {
        if ("off".equals(provider.name())) throw AiProblems.unavailable();
        if (external() && !consent) {
            throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"AI_CONSENT_REQUIRED",
                    "Hãy đồng ý gửi nội dung của lần này tới Gemini trước khi tiếp tục.");
        }
    }

    private <T> T run(UUID user, UUID id, AiProvider.Operation op, Map<String, ?> data, AiProvider.Image image,
                      boolean consent, Function<JsonNode,T> validator) {
        requireConsent(consent);
        reserve(user,id,op);
        long started = System.nanoTime();
        AiProvider.Reply reply = null;
        try {
            reply = provider.generate(op,json.valueToTree(data),image);
            T result;
            try {
                result = validator.apply(reply.content());
            } catch (ApiFailure error) {
                if (error.code().equals("INVALID_LEARNING_TEXT")) throw AiProblems.invalidResponse();
                throw error;
            }
            finish(id,reply,"OK",null,started);
            return result;
        } catch (RuntimeException error) {
            String code = error instanceof ApiFailure failure ? failure.code() : "AI_UNAVAILABLE";
            finish(id,reply,"FAILED",code,started);
            if (error instanceof ApiFailure failure) throw failure;
            throw AiProblems.network();
        }
    }

    private void reserve(UUID user, UUID id, AiProvider.Operation op) {
        String key = op == OCR ? "OCR" : "AI";
        int limit = op == OCR ? ocrLimit : aiLimit;
        transactions.executeWithoutResult(tx -> {
            int claimed = limit == 0 ? 0 : jdbc.sql("""
                    INSERT INTO ai_quota_counters(user_id,quota_key,day,used) VALUES (:user,:key,:day,1)
                    ON CONFLICT (user_id,quota_key,day) DO UPDATE SET used=ai_quota_counters.used+1
                    WHERE ai_quota_counters.used<:limit
                    """).param("user",user).param("key",key).param("day",day()).param("limit",limit).update();
            if (claimed == 0) throw new ApiFailure(HttpStatus.TOO_MANY_REQUESTS,"AI_QUOTA",
                    "Đã hết hạn mức hôm nay. Hạn mức làm mới lúc 00:00 UTC.");
            jdbc.sql("""
                    INSERT INTO ai_usage_logs(request_id,user_id,operation,provider,model,status)
                    VALUES (:id,:user,:op,:provider,:model,'RUNNING')
                    """).param("id",id).param("user",user).param("op",op.name())
                    .param("provider",provider.name()).param("model",provider.model()).update();
        });
    }

    private void finish(UUID id, AiProvider.Reply reply, String status, String code, long start) {
        Integer input = reply == null ? null : reply.inputTokens();
        Integer output = reply == null ? null : reply.outputTokens();
        BigDecimal cost = input == null || output == null || inputRate.signum() + outputRate.signum() == 0
                ? null : inputRate.multiply(BigDecimal.valueOf(input))
                        .add(outputRate.multiply(BigDecimal.valueOf(output))).movePointLeft(6);
        jdbc.sql("""
                UPDATE ai_usage_logs SET input_tokens=:input,output_tokens=:output,estimated_cost_usd=:cost,
                    status=:status,error_code=:code,latency_ms=:latency WHERE request_id=:id
                """).param("id",id).param("input",input).param("output",output).param("cost",cost)
                .param("status",status).param("code",code).param("latency",(System.nanoTime()-start)/1_000_000).update();
    }

    public static boolean validSpan(String text, int start, int end, String surface) {
        return start >= 0 && end > start && end <= text.length()
                && !Character.isLowSurrogate(text.charAt(start))
                && (end == text.length() || !Character.isLowSurrogate(text.charAt(end)))
                && text.substring(start,end).equals(surface);
    }

    private static WordSuggestion suggestion(JsonNode item) {
        return new WordSuggestion(field(item,"surface",100,true),field(item,"lemma",100,false),
                field(item,"pos",20,true),field(item,"meaningVi",240,true),field(item,"exampleKo",250,false),
                field(item,"exampleVi",250,false)).checked();
    }

    private static String field(JsonNode node, String name, int max, boolean required) {
        JsonNode value = node.path(name);
        if (!value.isTextual()) throw AiProblems.invalidResponse();
        return WordSuggestion.text(value.textValue(),max,required);
    }

    private static JsonNode array(JsonNode node, String name, int max) {
        var value = node.path(name);
        if (!value.isArray() || value.size() > max) throw AiProblems.invalidResponse();
        return value;
    }

    private static int index(JsonNode node, String name) {
        var value = node.path(name);
        if (!value.isIntegralNumber() || !value.canConvertToInt() || value.intValue() < 0) throw AiProblems.invalidResponse();
        return value.intValue();
    }

    private LocalDate day() { return LocalDate.ofInstant(clock.instant(),ZoneOffset.UTC); }
}
