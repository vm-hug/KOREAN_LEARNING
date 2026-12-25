package com.koreanlearning.skills;

import com.koreanlearning.common.Publication;
import com.koreanlearning.user.UserAccount.Level;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

final class SkillDtos {
    enum Skill { LISTENING, SENTENCE, GRAMMAR }

    record Token(@NotBlank @Size(max=32) String id, @NotBlank @Size(max=100) String text) {}
    record Example(@NotBlank @Size(max=250) String korean, @NotBlank @Size(max=250) String vietnamese) {}
    record Lesson(UUID id, String title, Level level, String topic, String explanationVi, List<Example> examples,
                  List<String> relatedWords, Publication status, int version, Instant completedAt) {}
    record LessonDetail(Lesson lesson, List<Exercise> exercises) {}
    record LessonWrite(@NotBlank @Size(max=120) String title, @NotNull Level level,
                       @NotBlank @Size(max=80) String topic, @NotBlank @Size(max=5000) String explanationVi,
                       @NotEmpty @Size(max=12) List<@NotNull @Valid Example> examples,
                       @Size(max=12) List<@NotBlank @Size(max=100) String> relatedWords, @Positive Integer version) {}

    record Exercise(UUID id, Skill skill, Level level, UUID lessonId, String prompt, List<Token> tokens,
                    boolean audioAvailable, int version, String audioCredit) {}
    record ExerciseWrite(@NotNull Skill skill, @NotNull Level level, UUID lessonId,
                         @NotBlank @Size(max=400) String prompt, @NotBlank @Size(max=1200) String explanation,
                         @NotNull @Size(max=20) List<@NotNull @Valid Token> tokens,
                         @NotNull @Size(max=8) List<@NotNull @Size(max=20) List<@NotBlank @Size(max=32) String>> acceptedOrders,
                         @NotNull @Size(max=10) List<@NotBlank @Size(max=250) String> acceptedTexts,
                         @Positive Integer version) {}
    record StaffExercise(Exercise exercise, String explanation, List<List<String>> acceptedOrders,
                         List<String> acceptedTexts, Publication status, boolean canSynthesize) {}
    record Attempt(@NotNull UUID eventId, @Positive int version, @Size(max=250) String text,
                   @Size(max=20) List<@NotBlank @Size(max=32) String> tokenIds) {}
    record Feedback(UUID eventId, boolean correct, String answer, String expected, String explanation,
                    int differenceAt) {}
    record PracticeMistake(UUID exerciseId, Skill skill, String prompt, Feedback feedback, Instant submittedAt) {}
    record StatusChange(@NotNull Publication status, @Positive int version) {}
    record Audio(byte[] data, String mediaType) {}
    record WritingTemplates(List<String> texts, String guide, String source) {}
    record WritingAttempt(@NotNull UUID eventId, UUID deckId, @NotBlank @Size(max=80) String text,
                          @Min(1) @Max(80) int characterCount) {}
    record WritingResult(UUID id, String text, int characterCount, Instant completedAt) {}
    record Worksheet(UUID deckId, @Size(max=80) String text, @Min(1) @Max(8) int repetitions,
                     @Min(12) @Max(28) int cellMm) {}
}
