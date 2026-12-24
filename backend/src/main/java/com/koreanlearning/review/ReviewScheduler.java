package com.koreanlearning.review;

import java.time.Duration;
import java.time.Instant;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Component
class ReviewScheduler {

    static final String VERSION = "srs-1";
    enum Rating { AGAIN, HARD, GOOD, EASY }
    enum State { NEW, LEARNING, REVIEW, RELEARNING }

    record Progress(State state, Instant due, int interval, double ease, int repetitions, int lapses, int version) {
        static Progress fresh() { return new Progress(State.NEW,null,0,2.5,0,0,0); }
    }

    private final int maximumInterval;

    ReviewScheduler(@Value("${app.review.maximum-interval-days:3650}") int maximumInterval) {
        if (maximumInterval < 4) throw new IllegalArgumentException("Review maximum must be at least 4 days");
        this.maximumInterval = maximumInterval;
    }

    Progress next(Progress before, Rating rating, Instant now) {
        int interval = before.interval();
        double ease = before.ease();
        int repetitions = before.repetitions();
        int lapses = before.lapses();
        if (before.state()==State.REVIEW) {
            return switch (rating) {
                case AGAIN -> minuteReview(before, now, 1, State.RELEARNING, floor(ease-0.2), lapses+1);
                case HARD -> daily(before, now, interval*1.2, floor(ease-0.15), repetitions, lapses);
                case GOOD -> daily(before, now, interval*ease, ease, repetitions+1, lapses);
                case EASY -> daily(before, now, interval*ease*1.3, ease+0.15, repetitions+1, lapses);
            };
        }
        boolean relearning = before.state()==State.RELEARNING;
        State learning = relearning ? State.RELEARNING : State.LEARNING;
        return switch (rating) {
            case AGAIN -> minuteReview(before, now, 1, learning, ease, lapses);
            case HARD -> minuteReview(before, now, 10, learning, ease, lapses);
            case GOOD -> daily(before, now, relearning ? Math.max(1,interval/2.0) : 1, ease, repetitions+1, lapses);
            case EASY -> daily(before, now, relearning ? Math.max(1,interval/2.0) : 4, ease, repetitions+1, lapses);
        };
    }

    private Progress daily(Progress before, Instant now, double days, double ease, int repetitions, int lapses) {
        int interval = (int) Math.max(1,Math.min(maximumInterval,Math.round(days)));
        return new Progress(State.REVIEW,now.plus(Duration.ofDays(interval)),interval,ease,repetitions,lapses,before.version()+1);
    }

    private static Progress minuteReview(Progress before, Instant now, long minutes, State state, double ease, int lapses) {
        return new Progress(state,now.plus(Duration.ofMinutes(minutes)),before.interval(),ease,before.repetitions(),lapses,
                before.version()+1);
    }

    private static double floor(double ease) { return Math.max(1.3,ease); }
}
