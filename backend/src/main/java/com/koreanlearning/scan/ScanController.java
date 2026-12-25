package com.koreanlearning.scan;

import static com.koreanlearning.scan.ScanDtos.*;

import com.koreanlearning.ai.AiService;
import com.koreanlearning.common.Page;
import com.koreanlearning.learning.LearningImportService;
import com.koreanlearning.security.FirebaseIdentity;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/v1/scans")
class ScanController {

    private final ScanService scans;
    private final AiService ai;

    ScanController(ScanService scans, AiService ai) {
        this.scans=scans;
        this.ai=ai;
    }

    @GetMapping
    Page<History> history(@AuthenticationPrincipal FirebaseIdentity who, @RequestParam(defaultValue="0") int page,
                          @RequestParam(defaultValue="20") int size) { return scans.history(who,page,size); }

    @PostMapping(consumes=MediaType.APPLICATION_JSON_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    Document create(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody Create input) {
        return scans.create(who,input);
    }

    @PostMapping(consumes=MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.ACCEPTED)
    Document image(@AuthenticationPrincipal FirebaseIdentity who,@RequestPart MultipartFile file,
                   @RequestParam(defaultValue="false") boolean history,@RequestParam(defaultValue="false") boolean consent) {
        return scans.image(who,file,history,consent);
    }

    @GetMapping("/sample-image")
    ResponseEntity<byte[]> sampleImage() {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).contentType(MediaType.IMAGE_PNG).body(ai.sampleImage());
    }

    @PostMapping("/demo")
    @ResponseStatus(HttpStatus.ACCEPTED)
    Document demo(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(defaultValue="false") boolean history) {
        return scans.demo(who,history);
    }

    @GetMapping("/{id}")
    Document get(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { return scans.get(who,id); }

    @PatchMapping("/{id}/text")
    Document edit(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,@Valid @RequestBody Edit input) {
        return scans.edit(who,id,input);
    }

    @PostMapping("/{id}/analyze")
    ResponseEntity<Document> analyze(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,
                                     @Valid @RequestBody Analyze input) {
        var document=scans.analyze(who,id,input);
        return document.status()==Status.PROCESSING ? ResponseEntity.accepted().body(document) : ResponseEntity.ok(document);
    }

    @PostMapping("/{id}/candidates")
    Candidate select(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,@Valid @RequestBody Selection input) {
        return scans.select(who,id,input);
    }

    @PostMapping("/{id}/candidates/selection")
    SelectionResult selectTerms(@AuthenticationPrincipal FirebaseIdentity who, @PathVariable UUID id,
                                @Valid @RequestBody Selection input) {
        return scans.selectTerms(who, id, input);
    }

    @PatchMapping("/{id}/candidates/{candidateId}")
    Candidate editCandidate(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,@PathVariable UUID candidateId,
                            @Valid @RequestBody CandidateEdit input) { return scans.editCandidate(who,id,candidateId,input); }

    @PostMapping("/{id}/save")
    LearningImportService.Result save(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,
                                       @Valid @RequestBody Save input) { return scans.save(who,id,input); }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void delete(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { scans.delete(who,id); }
}
