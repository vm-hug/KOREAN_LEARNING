package com.koreanlearning.review;

import static com.koreanlearning.review.ReviewDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1")
class ReviewController {

    private final ReviewService review;
    ReviewController(ReviewService review) { this.review=review; }

    @GetMapping("/review/queue")
    Queue queue(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(required=false) UUID deckId,
                @RequestParam(defaultValue="30") int limit) { return review.queue(who,deckId,limit); }

    @PostMapping("/study-sessions")
    Session start(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody Start input) {
        return review.start(who,input);
    }
    @GetMapping("/study-sessions/{id}")
    Session session(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { return review.current(who,id); }
    @PostMapping("/study-sessions/{id}/complete")
    Session finish(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { return review.finish(who,id); }
    @PostMapping("/reviews")
    Result rate(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody RatingInput input) { return review.rate(who,input); }

    @GetMapping("/me/stats")
    Statistics stats(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(defaultValue="WEEK") Period period) {
        return review.stats(who,period);
    }
    @GetMapping("/me/mistakes")
    Page<Mistake> mistakes(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(defaultValue="0") int page,
                           @RequestParam(defaultValue="20") int size) { return review.mistakes(who,page,size); }
}
