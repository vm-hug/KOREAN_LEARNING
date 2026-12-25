package com.koreanlearning.vocabulary;

import static com.koreanlearning.vocabulary.WordDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.media.MediaService;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount.Level;
import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1")
class VocabularyController {

    private final VocabularyService words;

    VocabularyController(VocabularyService words) { this.words = words; }

    @GetMapping("/categories")
    List<Category> categories(@AuthenticationPrincipal FirebaseIdentity identity) {
        return words.categories(identity);
    }

    @PostMapping("/admin/categories")
    @ResponseStatus(HttpStatus.CREATED)
    Category category(@AuthenticationPrincipal FirebaseIdentity identity, @Valid @RequestBody CategoryInput input) {
        return words.addCategory(identity, input);
    }

    @GetMapping("/words")
    Page<Summary> words(@AuthenticationPrincipal FirebaseIdentity identity, @RequestParam(defaultValue = "") String q,
                        @RequestParam(required = false) Level level, @RequestParam(required = false) PartOfSpeech pos,
                        @RequestParam(required = false) UUID category, @RequestParam(defaultValue = "false") boolean favorites,
                        @RequestParam(defaultValue = "false") boolean saved,
                        @RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "20") int size) {
        return words.list(identity, false, q, level, pos, category, favorites, saved, page, size);
    }

    @GetMapping("/admin/words")
    Page<Summary> adminWords(@AuthenticationPrincipal FirebaseIdentity identity, @RequestParam(defaultValue = "") String q,
                             @RequestParam(required = false) UUID category,
                             @RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "20") int size) {
        return words.list(identity, true, q, null, null, category, false, false, page, size);
    }

    @GetMapping("/words/{id}")
    Detail detail(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        return words.detail(identity, id, false);
    }

    @GetMapping("/admin/words/{id}")
    Detail adminDetail(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        return words.detail(identity, id, true);
    }

    @GetMapping("/words/{id}/illustration")
    ResponseEntity<byte[]> illustration(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        return image(words.illustration(identity, id, false));
    }

    @GetMapping("/admin/words/{id}/illustration")
    ResponseEntity<byte[]> adminIllustration(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        return image(words.illustration(identity, id, true));
    }

    @PutMapping("/admin/words/{id}/illustration")
    Detail setIllustration(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id,
                           @Valid @RequestBody Illustration body) {
        return words.setIllustration(identity, id, body);
    }

    private static ResponseEntity<byte[]> image(MediaService.CoverImage content) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .contentType(MediaType.parseMediaType(content.type())).body(content.content());
    }

    @PostMapping("/words")
    @ResponseStatus(HttpStatus.CREATED)
    Detail create(@AuthenticationPrincipal FirebaseIdentity identity, @Valid @RequestBody Write body) {
        return words.write(identity, null, false, body);
    }

    @PostMapping("/admin/words")
    @ResponseStatus(HttpStatus.CREATED)
    Detail adminCreate(@AuthenticationPrincipal FirebaseIdentity identity, @Valid @RequestBody Write body) {
        return words.write(identity, null, true, body);
    }

    @PatchMapping("/words/{id}")
    Detail edit(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id, @Valid @RequestBody Write body) {
        return words.write(identity, id, false, body);
    }

    @PatchMapping("/admin/words/{id}")
    Detail adminEdit(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id, @Valid @RequestBody Write body) {
        return words.write(identity, id, true, body);
    }

    @PatchMapping("/admin/words/{id}/publication")
    Detail publication(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id, @Valid @RequestBody Stage body) {
        return words.stage(identity, id, body);
    }

    @DeleteMapping("/words/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void archive(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        words.remove(identity, id);
    }

    @PostMapping("/me/favorites/words/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void favorite(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        words.favorite(identity, id, true);
    }

    @DeleteMapping("/me/favorites/words/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void unmark(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        words.favorite(identity, id, false);
    }
}
