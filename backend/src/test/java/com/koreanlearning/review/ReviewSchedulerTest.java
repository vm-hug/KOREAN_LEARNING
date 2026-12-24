package com.koreanlearning.review;

import static com.koreanlearning.review.ReviewScheduler.Rating.*;
import static com.koreanlearning.review.ReviewScheduler.State.*;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;
import java.time.Duration;
import org.junit.jupiter.api.Test;

class ReviewSchedulerTest {
    private final Instant now = Instant.parse("2026-12-23T17:00:00Z");
    private final ReviewScheduler scheduler = new ReviewScheduler(3650);

    @Test
    void freshAndLearningCardsUseFirstIntervals() {
        var fresh = ReviewScheduler.Progress.fresh();
        check(fresh, AGAIN, LEARNING, Duration.ofMinutes(1), 0);
        check(fresh, HARD, LEARNING, Duration.ofMinutes(10), 0);
        check(fresh, GOOD, REVIEW, Duration.ofDays(1), 1);
        check(fresh, EASY, REVIEW, Duration.ofDays(4), 4);

        var learning = scheduler.next(fresh, AGAIN, now);
        check(learning, AGAIN, LEARNING, Duration.ofMinutes(1), 0);
        check(learning, HARD, LEARNING, Duration.ofMinutes(10), 0);
        check(learning, GOOD, REVIEW, Duration.ofDays(1), 1);
        check(learning, EASY, REVIEW, Duration.ofDays(4), 4);
    }

    @Test
    void matureCardsUseEaseAndLapses() {
        var mature = new ReviewScheduler.Progress(REVIEW, now, 10, 2.5, 4, 1, 9);
        var lapse = check(mature, AGAIN, RELEARNING, Duration.ofMinutes(1), 10);
        assertThat(lapse.lapses()).isEqualTo(2);
        assertThat(lapse.ease()).isEqualTo(2.3);
        assertThat(check(mature, HARD, REVIEW, Duration.ofDays(12), 12).ease()).isEqualTo(2.35);
        check(mature, GOOD, REVIEW, Duration.ofDays(25), 25);
        assertThat(check(mature, EASY, REVIEW, Duration.ofDays(33), 33).ease()).isEqualTo(2.65);

        check(lapse, AGAIN, RELEARNING, Duration.ofMinutes(1), 10);
        check(lapse, HARD, RELEARNING, Duration.ofMinutes(10), 10);
        check(lapse, GOOD, REVIEW, Duration.ofDays(5), 5);
        check(lapse, EASY, REVIEW, Duration.ofDays(5), 5);
    }

    @Test
    void limitsEaseAndMaximumInterval() {
        var previous = new ReviewScheduler.Progress(REVIEW, now, 3600, 1.3, 7, 0, 4);
        assertThat(scheduler.next(previous, HARD, now).ease()).isEqualTo(1.3);
        assertThat(scheduler.next(previous, EASY, now).interval()).isEqualTo(3650);
    }

    private ReviewScheduler.Progress check(ReviewScheduler.Progress before, ReviewScheduler.Rating rating,
                                            ReviewScheduler.State state, Duration delay, int interval) {
        var result = scheduler.next(before, rating, now);
        assertThat(result.state()).isEqualTo(state);
        assertThat(result.due()).isEqualTo(now.plus(delay));
        assertThat(result.interval()).isEqualTo(interval);
        assertThat(result.version()).isEqualTo(before.version() + 1);
        return result;
    }
}
