package com.koreanlearning.ai;

import com.fasterxml.jackson.annotation.JsonProperty;
import com.koreanlearning.learning.LearningImportService.Target;
import com.koreanlearning.learning.WordSuggestion;
import com.koreanlearning.user.UserAccount.Level;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

final class TutorDtos {
    enum Scenario { RESTAURANT, AIRPORT, FRIENDS, TEACHER, DECK_PRACTICE }
    enum Status { PENDING, READY, FAILED }

    record Create(@NotBlank @Size(max=100) String title, @NotNull Level level, @NotNull Scenario scenario) {}
    record Rename(@NotBlank @Size(max=100) String title) {}
    record Send(@NotNull UUID requestId, @NotBlank @Size(max=1500) String text, boolean consent) {}
    record SaveWord(@NotNull UUID requestId, @Min(0) @Max(3) int index,
                    WordSuggestion edited, @Valid Target target) {}
    record Quiz(@NotNull UUID deckId, @Min(1) @Max(5) int count, boolean consent) {}

    record Conversation(UUID id, String title, Level level, Scenario scenario, Instant updatedAt, Instant retentionAt) {}
    record Reading(String surfaceRomanization, String romanization) {}
    record Message(UUID id, UUID requestId, String role, String text, List<WordSuggestion> suggestions,
                   String provider, String model, Status status, String errorCode, Instant createdAt) {
        @JsonProperty("suggestionReadings")
        public List<Reading> suggestionReadings() {
            return suggestions.stream().map(word -> new Reading(word.surfaceRomanization(), word.romanization())).toList();
        }
    }
    record Detail(Conversation conversation, List<Message> messages) {}
    record Turn(UUID requestId, Status status, Message message) {}
}
