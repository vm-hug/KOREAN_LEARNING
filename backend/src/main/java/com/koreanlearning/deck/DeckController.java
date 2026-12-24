package com.koreanlearning.deck;

import static com.koreanlearning.deck.DeckDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.deck.DeckRepository.Scope;
import com.koreanlearning.security.FirebaseIdentity;
import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1")
class DeckController {

    private final DeckService decks;
    DeckController(DeckService decks) { this.decks=decks; }

    @GetMapping("/decks")
    Page<Summary> mine(@AuthenticationPrincipal FirebaseIdentity identity, @RequestParam(defaultValue="") String q,
                       @RequestParam(required=false) UUID category, @RequestParam(defaultValue="0") int page,
                       @RequestParam(defaultValue="20") int size) {
        return decks.list(identity,Scope.LIBRARY,q,category,page,size);
    }

    @GetMapping("/catalog/decks")
    Page<Summary> catalog(@AuthenticationPrincipal FirebaseIdentity identity, @RequestParam(defaultValue="") String q,
                          @RequestParam(required=false) UUID category, @RequestParam(defaultValue="0") int page,
                          @RequestParam(defaultValue="20") int size) {
        return decks.list(identity,Scope.CATALOG,q,category,page,size);
    }

    @GetMapping("/admin/decks")
    Page<Summary> admin(@AuthenticationPrincipal FirebaseIdentity identity, @RequestParam(defaultValue="") String q,
                        @RequestParam(defaultValue="0") int page, @RequestParam(defaultValue="20") int size) {
        return decks.list(identity,Scope.STAFF,q,null,page,size);
    }

    @GetMapping("/decks/{id}")
    Summary get(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        return decks.detail(identity,id,false);
    }
    @GetMapping("/admin/decks/{id}")
    Summary adminGet(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        return decks.detail(identity,id,true);
    }

    @PostMapping("/decks")
    @ResponseStatus(HttpStatus.CREATED)
    Summary create(@AuthenticationPrincipal FirebaseIdentity identity, @Valid @RequestBody Write body) {
        return decks.write(identity,null,false,body);
    }
    @PostMapping("/admin/decks")
    @ResponseStatus(HttpStatus.CREATED)
    Summary adminCreate(@AuthenticationPrincipal FirebaseIdentity identity, @Valid @RequestBody Write body) {
        return decks.write(identity,null,true,body);
    }

    @PatchMapping("/decks/{id}")
    Summary edit(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id, @Valid @RequestBody Write body) {
        return decks.write(identity,id,false,body);
    }
    @PatchMapping("/admin/decks/{id}")
    Summary adminEdit(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id,@Valid @RequestBody Write body) {
        return decks.write(identity,id,true,body);
    }

    @PatchMapping("/admin/decks/{id}/publication")
    Summary stage(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id,@Valid @RequestBody Stage body) {
        return decks.stage(identity,id,body);
    }
    @PostMapping("/admin/decks/{id}/publish")
    Summary publish(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id) {
        return decks.stage(identity,id,new Stage(com.koreanlearning.common.Publication.PUBLISHED));
    }
    @DeleteMapping("/decks/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void archive(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id) { decks.archive(identity,id); }

    @GetMapping("/decks/{id}/cover")
    ResponseEntity<byte[]> cover(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id) {
        var image=decks.cover(identity,id,false);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).contentType(MediaType.parseMediaType(image.type()))
                .body(image.content());
    }

    @GetMapping("/decks/{id}/cards")
    List<Card> cards(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id) {
        return decks.cards(identity,id,false);
    }
    @GetMapping("/admin/decks/{id}/cover")
    ResponseEntity<byte[]> adminCover(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        var image = decks.cover(identity, id, true);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .contentType(MediaType.parseMediaType(image.type())).body(image.content());
    }
    @GetMapping("/admin/decks/{id}/cards")
    List<Card> adminCards(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id) {
        return decks.cards(identity,id,true);
    }
    @PostMapping("/decks/{id}/cards")
    @ResponseStatus(HttpStatus.CREATED)
    Card add(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id,@Valid @RequestBody AddCard body) {
        return decks.addCard(identity,id,false,body);
    }
    @PostMapping("/admin/decks/{id}/cards")
    @ResponseStatus(HttpStatus.CREATED)
    Card adminAdd(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id,@Valid @RequestBody AddCard body) {
        return decks.addCard(identity,id,true,body);
    }

    @PatchMapping("/decks/{id}/cards/{cardId}")
    List<Card> editCard(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id,@PathVariable UUID cardId,
                        @Valid @RequestBody EditCard body) { return decks.editCard(identity,id,cardId,false,body); }
    @PatchMapping("/admin/decks/{id}/cards/{cardId}")
    List<Card> adminEditCard(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id,@PathVariable UUID cardId,
                             @Valid @RequestBody EditCard body) { return decks.editCard(identity,id,cardId,true,body); }
    @DeleteMapping("/decks/{id}/cards/{cardId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void removeCard(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id,@PathVariable UUID cardId) {
        decks.removeCard(identity,id,cardId,false);
    }
    @DeleteMapping("/admin/decks/{id}/cards/{cardId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void adminRemoveCard(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id,@PathVariable UUID cardId) {
        decks.removeCard(identity,id,cardId,true);
    }
    @PostMapping("/me/decks/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void save(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id,@RequestBody(required=false) Save body) {
        decks.save(identity,id,body);
    }
    @DeleteMapping("/me/decks/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void unsave(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id) { decks.unsave(identity,id); }

    @PostMapping("/decks/{id}/copy")
    @ResponseStatus(HttpStatus.CREATED)
    Summary copy(@AuthenticationPrincipal FirebaseIdentity identity,@PathVariable UUID id) {
        return decks.copy(identity,id);
    }
}
