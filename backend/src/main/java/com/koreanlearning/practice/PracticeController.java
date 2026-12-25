package com.koreanlearning.practice;

import static com.koreanlearning.practice.PracticeDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount.Level;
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
class PracticeController {
    private final PracticeService practice;

    PracticeController(PracticeService practice) {
        this.practice = practice;
    }

    @GetMapping("/stories")
    Page<Summary> stories(@AuthenticationPrincipal FirebaseIdentity user, @RequestParam(required=false) Level level,
                          @RequestParam(defaultValue="0") int page, @RequestParam(defaultValue="20") int size) {
        return practice.catalog(user,Kind.STORY,level,null,page,size);
    }

    @GetMapping("/stories/{id}")
    Story story(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) {
        return practice.story(user,id);
    }

    @PutMapping("/stories/{id}/progress")
    Progress progress(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,
                      @Valid @RequestBody ProgressInput input) {
        return practice.read(user,id,input);
    }

    @PostMapping("/stories/{id}/words")
    SavedWord saveWord(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,
                       @Valid @RequestBody SaveWord input) {
        return practice.saveWord(user,id,input);
    }

    @GetMapping("/stories/{id}/audio")
    ResponseEntity<byte[]> audio(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,
                                 @RequestParam int version) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).contentType(MediaType.parseMediaType("audio/wav"))
                .body(practice.audio(user,id,version));
    }

    @GetMapping("/topik/exams")
    Page<Summary> exams(@AuthenticationPrincipal FirebaseIdentity user, @RequestParam(required=false) Integer band,
                        @RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="20") int size) {
        return practice.catalog(user,Kind.TOPIK,null,band,page,size);
    }

    @GetMapping("/topik/exams/{id}")
    Exam exam(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) {
        return practice.exam(user,id);
    }

    @PostMapping("/stories/{id}/attempts")
    AttemptView readQuestions(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) {
        return practice.start(user,id,Kind.STORY);
    }

    @PostMapping("/topik/exams/{id}/attempts")
    AttemptView startExam(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) {
        return practice.start(user,id,Kind.TOPIK);
    }

    @GetMapping("/practice-attempts/{id}")
    AttemptView attempt(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) {
        return practice.attempt(user,id,null,false);
    }

    @PutMapping("/practice-attempts/{id}/answer")
    AttemptView answer(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@Valid @RequestBody Choice input) {
        return practice.attempt(user,id,input,false);
    }

    @PostMapping("/practice-attempts/{id}/submit")
    AttemptView submit(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) {
        return practice.attempt(user,id,null,true);
    }

    @GetMapping("/admin/practice-materials")
    Page<StaffSummary> staff(@AuthenticationPrincipal FirebaseIdentity user,@RequestParam Kind kind,
                             @RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="20") int size) {
        return practice.staff(user,kind,page,size);
    }

    @GetMapping("/admin/practice-materials/{id}")
    StaffDetail detail(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) {
        return practice.detail(user,id);
    }

    @PostMapping("/admin/practice-materials")
    StaffDetail create(@AuthenticationPrincipal FirebaseIdentity user,@Valid @RequestBody MaterialWrite input) {
        return practice.save(user,null,input);
    }

    @PutMapping("/admin/practice-materials/{id}")
    StaffDetail save(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,
                     @Valid @RequestBody MaterialWrite input) {
        return practice.save(user,id,input);
    }

    @PatchMapping("/admin/practice-materials/{id}/status")
    StaffDetail stage(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@Valid @RequestBody Stage input) {
        return practice.stage(user,id,input);
    }

    @PostMapping(path="/admin/practice-materials/{id}/audio",consumes=MediaType.MULTIPART_FORM_DATA_VALUE)
    StaffDetail upload(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@RequestParam int version,
                       @RequestPart MultipartFile file) {
        return practice.upload(user,id,version,file);
    }
}
