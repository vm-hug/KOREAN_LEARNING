package com.koreanlearning.scan;

import com.fasterxml.jackson.annotation.JsonProperty;
import com.koreanlearning.learning.LearningImportService.Target;
import com.koreanlearning.learning.WordSuggestion;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

final class ScanDtos {
    enum Source { TEXT, DEVICE, IMAGE, DEMO }
    enum Status { PROCESSING, READY, FAILED }
    enum Job { OCR, ANALYZE }

    record Create(@NotBlank @Size(max=6000) String text, boolean history, boolean onDevice) {}
    record Edit(@Positive int revision, @Size(max=6000) @NotNull String text) {}
    record Analyze(@Positive int revision, boolean consent) {}
    record Selection(@Positive int revision, @Min(0) int startOffset, @Positive int endOffset, boolean consent) {}
    record CandidateEdit(@Positive int revision, @NotNull WordSuggestion word) {}
    record Save(@Positive int revision, @NotNull UUID requestId,
                @NotEmpty @Size(max=16) List<@NotNull UUID> candidateIds, @Valid Target target) {}

    record Candidate(UUID id, WordSuggestion word, int startOffset, int endOffset) {
        @JsonProperty("surfaceRomanization")
        public String surfaceRomanization() { return word.surfaceRomanization(); }

        @JsonProperty("romanization")
        public String romanization() { return word.romanization(); }
    }
    record SelectionResult(List<Candidate> candidates) {}
    record Result(UUID id, String translationVi, String provider, String model, List<Candidate> candidates) {}
    record Document(UUID id, Source source, String originalText, String text, int revision, Status status,
                    UUID jobId, Job job, String errorCode, boolean history, Instant retentionAt, Result result) {}
    record History(UUID id, Source source, Status status, String preview, Instant updatedAt, Instant retentionAt) {}
}
