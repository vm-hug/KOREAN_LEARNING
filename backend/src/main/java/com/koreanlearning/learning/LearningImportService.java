package com.koreanlearning.learning;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.deck.DeckService;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import com.koreanlearning.vocabulary.VocabularyService;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class LearningImportService {
    public record Target(UUID deckId, @Size(max=100) String newDeckTitle, boolean reverse) {}
    public record SavedWord(UUID wordId, UUID meaningId, UUID cardId) {}
    public record Result(UUID deckId, List<SavedWord> words) {}

    private record Receipt(String input, String result) {}

    private final JdbcClient jdbc;
    private final ObjectMapper json;
    private final UserService users;
    private final DeckService decks;
    private final VocabularyService vocabulary;

    LearningImportService(JdbcClient jdbc, ObjectMapper json, UserService users, DeckService decks, VocabularyService vocabulary) {
        this.jdbc=jdbc;
        this.json=json;
        this.users=users;
        this.decks=decks;
        this.vocabulary=vocabulary;
    }

    @Transactional
    public Result save(FirebaseIdentity identity, UUID source, @NotNull UUID request, Object input,
                       List<WordSuggestion> words, Target target) {
        return save(identity, source, request, input, words, target, false);
    }

    @Transactional
    public Result saveWithRomanization(FirebaseIdentity identity, UUID source, @NotNull UUID request, Object input,
                                       List<WordSuggestion> words, Target target) {
        return save(identity, source, request, input, words, target, true);
    }

    private Result save(FirebaseIdentity identity, UUID source, UUID request, Object input,
                        List<WordSuggestion> words, Target target, boolean includeRomanization) {
        UUID user=users.active(identity).id();
        jdbc.sql("SELECT user_id FROM user_settings WHERE user_id=:user FOR UPDATE")
                .param("user",user).query(UUID.class).single();
        JsonNode normalized=json.valueToTree(input);
        var previous=jdbc.sql("""
                SELECT input::text,result::text FROM learning_imports WHERE owner_id=:user AND source_id=:source AND request_id=:request
                """).param("user",user).param("source",source).param("request",request)
                .query((rs,n) -> new Receipt(rs.getString(1),rs.getString(2))).optional();
        if (previous.isPresent()) {
            try {
                if (!normalized.equals(json.readTree(previous.get().input()))) {
                    throw new ApiFailure(HttpStatus.CONFLICT,"IMPORT_REQUEST_CHANGED","Mã lưu đã dùng cho lựa chọn khác.");
                }
                return json.readValue(previous.get().result(),Result.class);
            } catch (JsonProcessingException error) {
                throw new IllegalStateException("Invalid import receipt",error);
            }
        }
        UUID deckId=null;
        if (target!=null) {
            String title=WordSuggestion.text(target.newDeckTitle(),100,false);
            if (target.deckId()!=null && !title.isEmpty()) {
                throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"DECK_TARGET","Chọn một bộ hiện có hoặc nhập tên bộ mới.");
            }
            if (target.deckId()!=null || !title.isEmpty()) deckId=decks.importTarget(identity,target.deckId(),title);
        }
        var saved=new ArrayList<SavedWord>();
        for (var word : words) {
            var term=vocabulary.saveImportedSuggestion(identity,word,includeRomanization);
            UUID card=deckId == null ? null : decks.addImportedWord(identity,deckId,term.wordId(),term.meaningId(),target.reverse());
            var outcome=new SavedWord(term.wordId(),term.meaningId(),card);
            if (!saved.contains(outcome)) saved.add(outcome);
        }
        var result=new Result(deckId,List.copyOf(saved));
        jdbc.sql("""
                INSERT INTO learning_imports(owner_id,source_id,request_id,input,result)
                VALUES (:user,:source,:request,cast(:input as jsonb),cast(:result as jsonb))
                """).param("user",user).param("source",source).param("request",request)
                .param("input",normalized.toString()).param("result",json.valueToTree(result).toString()).update();
        return result;
    }
}
