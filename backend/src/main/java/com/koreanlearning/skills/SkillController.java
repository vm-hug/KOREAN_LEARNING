package com.koreanlearning.skills;

import static com.koreanlearning.skills.SkillDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount.Level;
import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/v1")
class SkillController {
    private final SkillService skills;
    private final WritingWorksheet worksheets;

    SkillController(SkillService skills, WritingWorksheet worksheets) {
        this.skills = skills;
        this.worksheets = worksheets;
    }

    @GetMapping("/grammar/lessons")
    List<Lesson> lessons(@AuthenticationPrincipal FirebaseIdentity user, @RequestParam(required=false) Level level) {
        return skills.lessons(user,level,false);
    }

    @GetMapping("/grammar/lessons/{id}")
    LessonDetail lesson(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) { return skills.lesson(user,id); }

    @PostMapping("/grammar/lessons/{id}/complete")
    Lesson complete(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) { return skills.completeLesson(user,id); }

    @GetMapping("/exercises")
    List<Exercise> exercises(@AuthenticationPrincipal FirebaseIdentity user, @RequestParam Skill skill, @RequestParam(required=false) Level level) {
        return skills.exercises(user,skill,level);
    }

    @GetMapping("/skill-mistakes")
    Page<PracticeMistake> mistakes(@AuthenticationPrincipal FirebaseIdentity user,@RequestParam(defaultValue="0") int page,
                                   @RequestParam(defaultValue="20") int size) { return skills.mistakes(user,page,size); }

    @GetMapping("/exercises/{id}")
    Exercise exercise(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id) { return skills.exercise(user,id); }

    @GetMapping("/exercises/{id}/audio")
    ResponseEntity<byte[]> audio(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@RequestParam int version) {
        var audio = skills.audio(user,id,version);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).contentType(MediaType.parseMediaType(audio.mediaType())).body(audio.data());
    }

    @PostMapping("/exercises/{id}/attempts")
    Feedback submit(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@Valid @RequestBody Attempt input) {
        return skills.submit(user,id,input);
    }

    @GetMapping("/writing/templates")
    WritingTemplates templates(@AuthenticationPrincipal FirebaseIdentity user,@RequestParam(required=false) UUID deckId,
                               @RequestParam(required=false) String text) { return skills.writingTemplates(user,deckId,text); }

    @PostMapping("/writing/attempts")
    WritingResult writing(@AuthenticationPrincipal FirebaseIdentity user,@Valid @RequestBody WritingAttempt input) {
        return skills.writeAttempt(user,input);
    }

    @PostMapping("/writing/worksheets")
    ResponseEntity<byte[]> worksheet(@AuthenticationPrincipal FirebaseIdentity user,@Valid @RequestBody Worksheet input) {
        var templates = skills.writingTemplates(user,input.deckId(),input.deckId() == null ? input.text() : null);
        var texts = templates.texts();
        if (input.deckId() != null && input.text() != null) {
            String text = SkillService.korean(input.text(),80);
            if (!texts.contains(text)) throw SkillService.invalid("Văn bản phải thuộc bộ thẻ đã chọn.");
            texts = List.of(text);
        }
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).contentType(MediaType.APPLICATION_PDF)
                .header("Content-Disposition","attachment; filename=\"hangul-worksheet.pdf\"")
                .body(worksheets.render(texts,input.repetitions(),input.cellMm()));
    }

    @GetMapping("/admin/grammar")
    List<Lesson> staffLessons(@AuthenticationPrincipal FirebaseIdentity user) { return skills.lessons(user,null,true); }

    @PostMapping("/admin/grammar")
    Lesson createLesson(@AuthenticationPrincipal FirebaseIdentity user,@Valid @RequestBody LessonWrite input) {
        return skills.saveLesson(user,null,input);
    }

    @PutMapping("/admin/grammar/{id}")
    Lesson editLesson(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@Valid @RequestBody LessonWrite input) {
        return skills.saveLesson(user,id,input);
    }

    @PatchMapping("/admin/grammar/{id}/status")
    Lesson lessonStatus(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@Valid @RequestBody StatusChange input) {
        return skills.publishLesson(user,id,input);
    }

    @GetMapping("/admin/exercises")
    List<StaffExercise> staffExercises(@AuthenticationPrincipal FirebaseIdentity user) { return skills.staffExercises(user); }

    @PostMapping("/admin/exercises")
    StaffExercise createExercise(@AuthenticationPrincipal FirebaseIdentity user,@Valid @RequestBody ExerciseWrite input) {
        return skills.saveExercise(user,null,input);
    }

    @PutMapping("/admin/exercises/{id}")
    StaffExercise editExercise(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@Valid @RequestBody ExerciseWrite input) {
        return skills.saveExercise(user,id,input);
    }

    @PatchMapping("/admin/exercises/{id}/status")
    StaffExercise exerciseStatus(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@Valid @RequestBody StatusChange input) {
        return skills.publishExercise(user,id,input);
    }

    @PostMapping("/admin/exercises/{id}/audio/synthesize")
    StaffExercise synthesizeAudio(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@RequestParam int version) {
        return skills.synthesizeAudio(user,id,version);
    }

    @PostMapping(path="/admin/exercises/{id}/audio",consumes=MediaType.MULTIPART_FORM_DATA_VALUE)
    StaffExercise uploadAudio(@AuthenticationPrincipal FirebaseIdentity user,@PathVariable UUID id,@RequestParam int version,
                              @RequestPart MultipartFile file) { return skills.uploadAudio(user,id,version,file); }
}
