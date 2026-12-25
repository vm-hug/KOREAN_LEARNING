package com.koreanlearning.review;

import com.koreanlearning.security.FirebaseIdentity;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/review/offline-packs")
class OfflineReviewController {
    private final OfflineReviewService offline;

    OfflineReviewController(OfflineReviewService offline) {
        this.offline=offline;
    }

    @PostMapping
    ResponseEntity<OfflineReviewService.Pack> download(@AuthenticationPrincipal FirebaseIdentity user,
                                                      @Valid @RequestBody OfflineReviewService.Download input) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(offline.download(user,input));
    }

    @GetMapping("/{id}/status")
    OfflineReviewService.Status status(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) {
        return offline.status(user,id);
    }

    @PostMapping("/{id}/events")
    ReviewDtos.Result sync(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,
                           @Valid @RequestBody OfflineReviewService.Event input) {
        return offline.sync(user,id,input);
    }
}
