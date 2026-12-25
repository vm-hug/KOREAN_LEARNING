package com.koreanlearning.quiz;

import jakarta.validation.constraints.*;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.UUID;

final class QuizDtos {
    enum QuestionType { CHOICE, FILL }
    enum Availability { READY, MINI, NOT_ENOUGH, ACCESS_CHANGED }
    record Option(UUID id, String text) {}
    record Question(UUID id, QuestionType type, String prompt, List<Option> options) {}
    record Snapshot(Question question, UUID correctOption, String expected, String korean, String explanation, List<UUID> paidDecks) {}
    record Weekly(UUID id, LocalDate weekStart, String timezone, Availability status, int count, int learnedCount,
                  UUID attemptId, Instant submittedAt) {}
    record Submission(@NotNull @Size(max=20) Map<@NotNull UUID,@NotBlank @Size(max=250) String> answers) {}
    record ItemResult(UUID id, String prompt, String answer, String expected, String korean, boolean correct, String explanation) {}
    record Report(int score, int total, List<ItemResult> items, List<String> weakWords) {}
    record Attempt(UUID id, UUID quizId, LocalDate weekStart, List<Question> questions, Instant submittedAt, Report report) {}
    record History(UUID id, LocalDate weekStart, Instant submittedAt, int score, int total) {}
    record Mistake(UUID attemptId, UUID questionId, String front, String expected, String answer, String explanation,
                   Instant createdAt) {}
}
