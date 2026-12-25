package com.koreanlearning.vocabulary;

import static com.koreanlearning.vocabulary.WordDtos.*;

import com.koreanlearning.admin.AdminAudit;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.common.Publication;
import com.koreanlearning.learning.WordSuggestion;
import com.koreanlearning.media.MediaService;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount;
import com.koreanlearning.user.UserAccount.Role;
import com.koreanlearning.user.UserService;
import java.text.Normalizer;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Objects;
import java.util.UUID;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class VocabularyService {

    private final VocabularyRepository repo;
    private final UserService users;
    private final AdminAudit audit;
    private final MediaService media;

    VocabularyService(VocabularyRepository repo, UserService users, AdminAudit audit, MediaService media) {
        this.repo = repo;
        this.users = users;
        this.audit = audit;
        this.media = media;
    }

    Page<Summary> list(FirebaseIdentity identity, boolean staff, String query, UserAccount.Level level,
                       PartOfSpeech pos, UUID category, boolean favorites, boolean saved, int page, int size) {
        UserAccount actor = actor(identity, staff);
        if (query.length() > 120) throw invalid("Từ khóa tối đa 120 ký tự.");
        var result = repo.list(actor.id(), staff, normalized(query), level == null ? "" : level.name(),
                pos == null ? "" : pos.name(), category, favorites, saved, page, size);
        return new Page<>(result.items().stream().map(w -> w.summary(editable(actor, w, staff))).toList(),
                result.page(), result.size(), result.total());
    }

    List<Category> categories(FirebaseIdentity identity) {
        users.active(identity);
        return repo.categories();
    }

    @Transactional
    Category addCategory(FirebaseIdentity identity, CategoryInput body) {
        users.requireStaff(identity);
        String slug = normalized(body.slug());
        if (!slug.matches("[a-z0-9]+(?:-[a-z0-9]+)*")) throw invalid("Mã chủ đề dùng chữ thường, số và dấu gạch ngang.");
        try {
            return repo.addCategory(slug, optionalText(body.name()));
        } catch (DuplicateKeyException error) {
            throw new ApiFailure(HttpStatus.CONFLICT, "CATEGORY_EXISTS", "Mã chủ đề đã được sử dụng.");
        }
    }

    @Transactional(readOnly = true)
    Detail detail(FirebaseIdentity identity, UUID id, boolean staff) {
        var actor = actor(identity, staff);
        var word = repo.find(id, actor.id(), false).filter(w -> visible(w, actor.id(), staff)).orElseThrow(VocabularyService::missing);
        return details(word, editable(actor, word, staff));
    }

    @Transactional
    Detail write(FirebaseIdentity identity, UUID id, boolean staff, Write body) {
        var actor = actor(identity, staff);
        String hangul = optionalText(body.hangul());
        if (hangul == null || !hangul.matches("(?s).*\\p{IsHangul}.*")) throw invalid("Hãy nhập từ có chữ Hangul.");
        var meanings = body.meanings().stream().map(VocabularyService::optionalText).toList();
        if (meanings.stream().anyMatch(Objects::isNull)) throw invalid("Nghĩa tiếng Việt không được để trống.");
        if (new HashSet<>(meanings.stream().map(VocabularyService::normalized).toList()).size() != meanings.size()) {
            throw invalid("Các nghĩa tiếng Việt phải khác nhau.");
        }
        var categoryIds = emptyIfNull(body.categoryIds());
        categoryIds.forEach(this::requireCategory);
        var examples = emptyIfNull(body.examples());
        examples.forEach(VocabularyService::checkHighlight);
        try {
            UUID wordId = id;
            if (wordId == null) {
                wordId = repo.insert(staff ? null : actor.id(), actor.id(), body, hangul, normalized(hangul),
                        normalized(meanings.getFirst()), staff);
            } else {
                var current = forEdit(wordId, actor, staff);
                if (body.version() != null && body.version() != current.version()) {
                    throw new ApiFailure(HttpStatus.CONFLICT, "WORD_CHANGED", "Từ đã thay đổi. Hãy tải lại trước khi sửa.");
                }
                repo.update(wordId, body, hangul, normalized(hangul), normalized(meanings.getFirst()));
            }
            repo.replaceMeanings(wordId, meanings);
            repo.replaceExamples(wordId, examples);
            repo.replaceCategories(wordId, categoryIds);
            return details(repo.find(wordId, actor.id(), false).orElseThrow(), true);
        } catch (DuplicateKeyException error) {
            throw new ApiFailure(HttpStatus.CONFLICT, "WORD_EXISTS", "Từ và nghĩa này đã có trong kho tương ứng.");
        }
    }

    @Transactional
    Detail setIllustration(FirebaseIdentity identity, UUID id, Illustration update) {
        var actor = users.requireStaff(identity);
        var word = forEdit(id, actor, true);
        if (update.version() != word.version()) {
            throw new ApiFailure(HttpStatus.CONFLICT, "WORD_CHANGED", "Từ đã thay đổi. Hãy tải lại trước khi sửa.");
        }
        if (Objects.equals(word.illustrationMediaId(), update.mediaId())) return details(word, true);
        if (update.mediaId() != null) media.requireOwnedWordIllustration(actor.id(), update.mediaId());
        repo.updateIllustration(id, update.mediaId());
        return details(repo.find(id, actor.id(), false).orElseThrow(), true);
    }

    @Transactional(readOnly = true)
    MediaService.CoverImage illustration(FirebaseIdentity identity, UUID id, boolean staff) {
        var actor = actor(identity, staff);
        var word = repo.find(id, actor.id(), false)
                .filter(w -> visible(w, actor.id(), staff) && w.illustrationMediaId() != null)
                .orElseThrow(VocabularyService::missing);
        return media.readAuthorizedWordIllustration(word.illustrationMediaId());
    }

    @Transactional
    Detail stage(FirebaseIdentity identity, UUID id, Stage stage) {
        var actor = users.requireStaff(identity);
        var word = forEdit(id, actor, true);
        word.status().checkTransition(stage.status(), actor.role());
        if (word.status() == stage.status()) return details(word, true);
        try {
            repo.updateStatus(id, stage.status());
        } catch (DuplicateKeyException error) {
            throw new ApiFailure(HttpStatus.CONFLICT, "WORD_EXISTS", "Từ và nghĩa này đã có trong kho chung.");
        }
        audit.recordPublication(actor.id(), AdminAudit.Content.WORD, id, word.status(), stage.status());
        var updated = repo.find(id, actor.id(), false).orElseThrow();
        return details(updated, editable(actor, updated, true));
    }

    @Transactional
    void remove(FirebaseIdentity identity, UUID id) {
        var actor = users.active(identity);
        forEdit(id, actor, false);
        repo.updateStatus(id, Publication.ARCHIVED);
    }

    @Transactional
    void favorite(FirebaseIdentity identity, UUID id, boolean marked) {
        var user = users.active(identity).id();
        repo.find(id, user, false).filter(w -> visible(w, user, false)).orElseThrow(VocabularyService::missing);
        repo.favorite(user, id, marked);
    }

    public void requireCategory(UUID id) {
        if (id != null && !repo.categoryExists(id)) throw invalid("Chủ đề đã chọn không tồn tại.");
    }

    public StudyWord studyWord(UUID user, UUID id, UUID meaningId, boolean sharedOnly) {
        var word = repo.find(id, user, false).filter(w -> visible(w, user, false)).orElseThrow(VocabularyService::missing);
        if (sharedOnly && word.ownerId() != null) throw ApiFailure.forbidden();
        var meaning = repo.meanings(id).stream().filter(m -> meaningId == null || m.id().equals(meaningId))
                .findFirst().orElseThrow(() -> invalid("Nghĩa không thuộc từ hoặc đã được chỉnh sửa."));
        var example = repo.examples(id).stream().findFirst().orElse(null);
        return new StudyWord(id, meaning.id(), word.ownerId() == null, word.hangul(), meaning.meaningVi(),
                example == null ? null : example.sentenceKo(), example == null ? null : example.translationVi());
    }

    public record WordLink(UUID wordId, UUID meaningId) {}

    @Transactional
    public WordLink saveSuggestion(FirebaseIdentity identity, WordSuggestion input) {
        return saveSuggestion(users.active(identity), input, false);
    }

    @Transactional
    public WordLink saveImportedSuggestion(FirebaseIdentity identity, WordSuggestion input, boolean includeRomanization) {
        var actor = users.active(identity);
        var link = saveSuggestion(actor, input, includeRomanization);
        repo.rememberSavedWord(actor.id(), link.wordId());
        return link;
    }

    private WordLink saveSuggestion(UserAccount actor, WordSuggestion input, boolean includeRomanization) {
        var word = input.checked();
        String term = normalized(word.lemma()), meaning = normalized(word.meaningVi());
        String romanization = includeRomanization ? word.romanization() : "";
        String storedRomanization = !romanization.isBlank() && romanization.length() <= 100 ? romanization : null;
        var existing = repo.exactMeaning(actor.id(),term,meaning,storedRomanization != null);
        if (existing.isPresent()) {
            repo.fillRomanization(actor.id(), existing.get().wordId(), storedRomanization);
            return existing.get();
        }
        var level = actor.level() == null ? UserAccount.Level.BEGINNER : actor.level();
        var draft = new Write(word.lemma(),word.lemma(),PartOfSpeech.valueOf(word.pos()),level,storedRomanization,null,
                List.of(word.meaningVi()),List.of(),List.of(),null);
        var inserted = repo.insertSuggestion(actor.id(),draft,term,meaning);
        if (inserted.isEmpty()) {
            var match = repo.exactMeaning(actor.id(),term,meaning,storedRomanization != null).orElseThrow(() ->
                    new ApiFailure(HttpStatus.CONFLICT,"WORD_CHANGED","Từ đã được cập nhật. Bạn có thể thử lại."));
            repo.fillRomanization(actor.id(), match.wordId(), storedRomanization);
            return match;
        }
        UUID id = inserted.get();
        repo.replaceMeanings(id,draft.meanings());
        if (!word.exampleKo().isEmpty()) repo.replaceExamples(id,List.of(new Example(word.exampleKo(),word.exampleVi())));
        return new WordLink(id,repo.meanings(id).getFirst().id());
    }

    private Detail details(VocabularyRepository.Word word, boolean editable) {
        return new Detail(word.summary(editable), word.romanization(), word.note(), word.version(), repo.meanings(word.id()),
                repo.examples(word.id()), repo.categoriesFor(word.id()), word.illustrationMediaId());
    }

    private static void checkHighlight(Example example) {
        Integer start = example.highlightStart(), end = example.highlightEnd();
        if (start == null && end == null) return;
        String sentence = example.sentenceKo();
        if (start == null || end == null || start < 0 || end <= start || end > sentence.length()
                || !sentence.equals(optionalText(sentence)) || Character.isLowSurrogate(sentence.charAt(start))
                || (end < sentence.length() && Character.isLowSurrogate(sentence.charAt(end)))
                || sentence.substring(start, end).isBlank()) {
            throw invalid("Vị trí đánh dấu trong câu ví dụ chưa hợp lệ.");
        }
    }

    private VocabularyRepository.Word forEdit(UUID id, UserAccount actor, boolean staff) {
        var word = repo.find(id, actor.id(), true).filter(w -> w.ownerId() == null
                ? staff : !staff && w.ownerId().equals(actor.id())).orElseThrow(VocabularyService::missing);
        if (!editable(actor, word, staff)) throw ApiFailure.forbidden();
        return word;
    }

    private UserAccount actor(FirebaseIdentity identity, boolean staff) {
        return staff ? users.requireStaff(identity) : users.active(identity);
    }

    private static boolean visible(VocabularyRepository.Word word, UUID actor, boolean staff) {
        return staff ? word.ownerId() == null : word.status() == Publication.PUBLISHED
                && (word.ownerId() == null || word.ownerId().equals(actor));
    }

    private static boolean editable(UserAccount actor, VocabularyRepository.Word word, boolean staff) {
        if (!staff) return actor.id().equals(word.ownerId()) && word.status() != Publication.ARCHIVED;
        return word.ownerId() == null && (actor.role() == Role.ADMIN || actor.id().equals(word.authorId())
                && (word.status() == Publication.DRAFT || word.status() == Publication.IN_REVIEW));
    }

    static String optionalText(String value) {
        return value == null || value.isBlank() ? null : Normalizer.normalize(value.strip(), Normalizer.Form.NFC);
    }

    static String normalized(String value) {
        return Normalizer.normalize(value.strip().toLowerCase(Locale.ROOT), Normalizer.Form.NFC);
    }

    private static <T> List<T> emptyIfNull(List<T> items) {
        return items == null ? List.of() : items;
    }

    private static ApiFailure invalid(String message) {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_WORD", message);
    }

    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND, "WORD_NOT_FOUND", "Không tìm thấy từ vựng.");
    }

    public record StudyWord(UUID wordId, UUID meaningId, boolean canonical, String korean, String vietnamese,
                            String exampleKo, String exampleVi) {}
}
