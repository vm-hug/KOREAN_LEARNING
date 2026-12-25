package com.koreanlearning.review;

import com.koreanlearning.review.ReviewScheduler.Rating;
import com.koreanlearning.review.ReviewScheduler.State;
import jakarta.validation.constraints.*;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

final class ReviewDtos {
    enum Order { ORDERED, SHUFFLED }
    enum Period { DAY, WEEK, MONTH }

    record Card(UUID cardId, UUID deckId, String direction, String front, String back,
                String romanization, String exampleKo, String exampleVi,
                Integer exampleHighlightStart, Integer exampleHighlightEnd, int version, State state, Instant dueAt) {}
    record Queue(List<Card> cards, long dueCount, long newCount, int newRemaining, UUID activeSessionId) {}
    record Start(UUID deckId, UUID mistakeCardId, Order order, @Min(1) @Max(50) Integer limit, String direction) {}
    record RatingInput(@NotNull UUID sessionId, @NotNull UUID cardId, @NotNull Rating rating, @NotNull UUID eventId,
                       @NotNull @Min(0) Integer baseVersion, @Min(0) @Max(300000) Integer durationMs) {}
    record Result(UUID eventId, UUID cardId, State state, Instant dueAt, int intervalDays, int version) {}
    record Summary(long reviewed, long remembered, long missed, long durationSeconds) {}
    record Session(UUID id, UUID deckId, String mode, Instant startedAt, Instant endedAt,
                   int totalCards, List<Card> pending, Summary summary) {}
    record Activity(LocalDate date, long reviewed, long remembered, long missed, long durationSeconds, long sessions) {}
    record Statistics(Period period, String timezone, LocalDate from, LocalDate to,
                      long todayReviewed, long todayDurationSeconds, long todayDue, long todayNew,
                      int dayNewLimit, int dayMinutesGoal, long remembered, int streak, List<Activity> days) {}
    record Mistake(UUID cardId, String front, String back, String direction, long timesForgotten, Instant lastForgotten,
                   boolean improved) {}
}
