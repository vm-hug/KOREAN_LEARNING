package com.koreanlearning.vocabulary.io;

import com.koreanlearning.deck.DeckService;
import com.koreanlearning.learning.LearningImportService;
import com.koreanlearning.security.FirebaseIdentity;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/v1")
class VocabularyFileController {
    private final VocabularyFiles files;
    private final VocabularyPdf pdf;
    private final DeckService decks;

    VocabularyFileController(VocabularyFiles files,VocabularyPdf pdf,DeckService decks) {
        this.files=files;
        this.pdf=pdf;
        this.decks=decks;
    }

    @PostMapping(path="/vocabulary-imports/preview",consumes=MediaType.MULTIPART_FORM_DATA_VALUE)
    VocabularyFiles.Preview preview(@AuthenticationPrincipal FirebaseIdentity user,@RequestPart MultipartFile file,
                                    @RequestParam(defaultValue="true") boolean header,
                                    @RequestParam(defaultValue="COMMA") VocabularyFiles.Separator separator,
                                    @RequestParam(defaultValue="0") int sheet) {
        return files.preview(user,file,header,separator,sheet);
    }

    @PostMapping("/vocabulary-imports/check")
    VocabularyFiles.Checked check(@AuthenticationPrincipal FirebaseIdentity user,
                                  @Valid @RequestBody VocabularyFiles.Check input) {
        return files.check(user,input);
    }

    @PostMapping("/vocabulary-imports")
    LearningImportService.Result commit(@AuthenticationPrincipal FirebaseIdentity user,
                                        @Valid @RequestBody VocabularyFiles.Commit input) {
        return files.commit(user,input);
    }

    @GetMapping("/decks/{id}/vocabulary.pdf")
    ResponseEntity<byte[]> pdf(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).contentType(MediaType.APPLICATION_PDF)
                .header("Content-Disposition","attachment; filename=\"tu-vung-tieng-han.pdf\"")
                .body(pdf.export(decks.exportDeck(user,id)));
    }
}
