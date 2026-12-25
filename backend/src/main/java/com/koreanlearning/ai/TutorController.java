package com.koreanlearning.ai;

import static com.koreanlearning.ai.TutorDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.learning.LearningImportService;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/ai")
class TutorController {
    private final TutorService tutor;
    private final AiService ai;
    private final UserService users;
    private final LearnerQuizDrafts drafts;

    TutorController(TutorService tutor,AiService ai,UserService users,LearnerQuizDrafts drafts) {
        this.tutor=tutor;
        this.ai=ai;
        this.users=users;
        this.drafts=drafts;
    }

    @GetMapping("/usage")
    AiService.Usage usage(@AuthenticationPrincipal FirebaseIdentity who) { return ai.usage(users.active(who).id()); }

    @GetMapping("/conversations")
    Page<Conversation> conversations(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(defaultValue="0") int page,
                                     @RequestParam(defaultValue="20") int size) { return tutor.list(who,page,size); }

    @PostMapping("/conversations")
    @ResponseStatus(HttpStatus.CREATED)
    Conversation create(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody Create input) {
        return tutor.create(who,input);
    }

    @GetMapping("/conversations/{id}")
    Detail detail(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { return tutor.detail(who,id); }

    @PatchMapping("/conversations/{id}")
    Conversation rename(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,@Valid @RequestBody Rename input) {
        return tutor.rename(who,id,input);
    }

    @PostMapping("/conversations/{id}/messages")
    ResponseEntity<Turn> send(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,@Valid @RequestBody Send input) {
        var turn=tutor.send(who,id,input);
        return turn.status()==Status.PENDING ? ResponseEntity.accepted().body(turn) : ResponseEntity.ok(turn);
    }

    @PostMapping("/conversations/{id}/messages/{messageId}/save")
    LearningImportService.Result save(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,
                                      @PathVariable UUID messageId,@Valid @RequestBody SaveWord input) {
        return tutor.saveWord(who,id,messageId,input);
    }

    @DeleteMapping("/conversations/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void delete(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { tutor.delete(who,id); }

    @PostMapping("/quiz-drafts")
    AiService.QuizDraft quiz(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody Quiz input) {
        return tutor.quiz(who,input);
    }

    @PostMapping("/quiz-drafts/practice")
    @ResponseStatus(HttpStatus.CREATED)
    LearnerQuizDrafts.Draft createPractice(@AuthenticationPrincipal FirebaseIdentity who, @Valid @RequestBody Quiz input) {
        return drafts.create(who, input);
    }

    @GetMapping("/quiz-drafts")
    Page<LearnerQuizDrafts.Summary> savedDrafts(@AuthenticationPrincipal FirebaseIdentity who,
                                               @RequestParam(defaultValue="0") int page,
                                               @RequestParam(defaultValue="20") int size) {
        return drafts.list(who, page, size);
    }

    @GetMapping("/quiz-drafts/{id}")
    LearnerQuizDrafts.Draft practice(@AuthenticationPrincipal FirebaseIdentity who, @PathVariable UUID id) {
        return drafts.get(who, id);
    }

    @PutMapping("/quiz-drafts/{id}/saved")
    LearnerQuizDrafts.Draft savePractice(@AuthenticationPrincipal FirebaseIdentity who, @PathVariable UUID id) {
        return drafts.save(who, id);
    }

    @PostMapping("/quiz-drafts/{id}/submit")
    LearnerQuizDrafts.Report grade(@AuthenticationPrincipal FirebaseIdentity who, @PathVariable UUID id,
                                   @Valid @RequestBody DraftAnswers input) {
        return drafts.grade(who, id, input.answers());
    }

    record DraftAnswers(@NotNull @Size(min=1,max=5) List<@NotNull Integer> answers) {}
}
