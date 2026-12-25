package com.koreanlearning.quiz;

import static com.koreanlearning.quiz.QuizDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1")
class QuizController {
    private final QuizService quizzes;

    QuizController(QuizService quizzes) { this.quizzes = quizzes; }

    @GetMapping("/quizzes/weekly")
    Weekly weekly(@AuthenticationPrincipal FirebaseIdentity who) { return quizzes.weekly(who,false); }

    @PostMapping("/quizzes/weekly")
    Weekly prepare(@AuthenticationPrincipal FirebaseIdentity who) { return quizzes.weekly(who,true); }

    @PostMapping("/quizzes/{id}/attempts")
    Attempt start(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { return quizzes.start(who,id); }

    @GetMapping("/quiz-attempts/{id}")
    Attempt attempt(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { return quizzes.attempt(who,id); }

    @PostMapping("/quiz-attempts/{id}/submit")
    Attempt submit(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,@Valid @RequestBody Submission input) {
        return quizzes.submit(who,id,input);
    }

    @GetMapping("/quizzes/history")
    List<History> history(@AuthenticationPrincipal FirebaseIdentity who) { return quizzes.history(who); }

    @GetMapping("/quiz-mistakes")
    Page<Mistake> mistakes(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(defaultValue="0") int page,
                           @RequestParam(defaultValue="20") int size) { return quizzes.mistakes(who,page,size); }
}
