package com.koreanlearning.practice;

import com.koreanlearning.common.Publication;
import com.koreanlearning.user.UserAccount.Level;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

final class PracticeDtos {
    enum Kind { STORY, TOPIK }
    enum Skill { READING, VOCABULARY, GRAMMAR }

    record Sentence(@NotBlank @Size(max=350) String korean, @NotBlank @Size(max=500) String vietnamese) {}
    record Word(@NotBlank @Size(max=100) String korean, @NotBlank @Size(max=180) String vietnamese) {}
    record Paragraph(@NotEmpty @Size(max=10) List<@NotNull @Valid Sentence> sentences,
                     @NotNull @Size(max=12) List<@NotNull @Valid Word> words) {}

    record Question(@NotNull Skill skill, @NotBlank @Size(max=700) String prompt,
                    @Size(max=1800) String passage,
                    @NotNull @Size(min=2,max=4) List<@NotBlank @Size(max=350) String> options,
                    @NotNull @Min(0) @Max(3) Integer correctIndex,
                    @NotBlank @Size(max=800) String explanation) {}
    record QuestionView(Skill skill, String prompt, String passage, List<String> options) {}

    record MaterialWrite(@NotNull Kind kind, @NotBlank @Size(max=120) String title,
                         @NotNull Level level, @NotBlank @Size(max=80) String topic,
                         @NotBlank @Size(max=300) String source, @Min(1) @Max(120) Integer minutes,
                         @Min(1) @Max(2) Integer topikBand,
                         @NotNull @Size(max=16) List<@NotNull @Valid Paragraph> paragraphs,
                         @NotEmpty @Size(max=40) List<@NotNull @Valid Question> questions,
                         @Positive Integer version) {}
    record Stage(@NotNull Publication status, @NotNull @Positive Integer version) {}
    record Summary(UUID id, Kind kind, String title, Level level, String topic, Integer minutes,
                   Integer topikBand, int paragraphCount, int questionCount, int paragraphsRead) {}
    record Story(Summary summary, int version, String source, List<Paragraph> paragraphs, boolean audioAvailable) {}
    record Exam(Summary summary, String source, List<AttemptHistory> history) {}
    record StaffSummary(Summary summary, Publication status, int version, boolean audioAvailable) {}
    record StaffDetail(StaffSummary material, String source, List<Paragraph> paragraphs, List<Question> questions) {}

    record ProgressInput(@NotNull @Positive Integer version, @NotNull @Min(1) @Max(16) Integer paragraphsRead) {}
    record Progress(int paragraphsRead, boolean complete) {}
    record SaveWord(@NotNull @Positive Integer version, @NotNull @Min(0) @Max(15) Integer paragraph,
                    @NotNull @Min(0) @Max(11) Integer word, UUID deckId, boolean reverse) {}
    record SavedWord(UUID wordId, UUID deckId) {}

    record Choice(@NotNull @Min(0) @Max(39) Integer question, @NotNull @Min(0) @Max(3) Integer option) {}
    record AttemptHistory(UUID id, Instant startedAt, Instant submittedAt, Integer score, int total) {}
    record QuestionResult(int question, int correctIndex, String explanation) {}
    record SkillScore(Skill skill, int score, int total) {}
    record Report(int score, int total, List<QuestionResult> feedback, List<SkillScore> skills) {}
    record AttemptView(UUID id, UUID materialId, Kind kind, String title, Instant expiresAt, Long remainingSeconds,
                       Instant submittedAt, Map<Integer,Integer> answers, List<QuestionView> questions, Report report) {}
}
