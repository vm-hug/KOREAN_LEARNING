package com.koreanlearning.reminder;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;
import java.time.LocalTime;
import java.time.ZoneId;
import org.junit.jupiter.api.Test;

class ReminderScheduleTest {
    @Test
    void defersMondayNightToTuesdayMorningAndHonorsTimezone() {
        Instant now = Instant.parse("2026-12-21T17:00:00Z");
        LocalTime study = LocalTime.of(23, 15);
        LocalTime quietStart = LocalTime.of(22, 0);
        LocalTime quietEnd = LocalTime.of(7, 0);
        assertThat(ReminderSchedule.next(now, ZoneId.of("Asia/Ho_Chi_Minh"), study, 1, quietStart, quietEnd))
                .isEqualTo(Instant.parse("2026-12-22T00:00:00Z"));
        assertThat(ReminderSchedule.next(now, ZoneId.of("Asia/Seoul"), study, 1, quietStart, quietEnd))
                .isEqualTo(Instant.parse("2026-12-21T22:00:00Z"));
    }

    @Test
    void handlesDaylightSavingGapAndDoesNotRepeatTheSameOccurrence() {
        ZoneId zone = ZoneId.of("America/New_York");
        LocalTime study = LocalTime.of(2, 30);
        Instant next = ReminderSchedule.next(Instant.parse("2026-03-08T05:00:00Z"), zone, study, 64, null, null);
        assertThat(next).isEqualTo(Instant.parse("2026-03-08T07:30:00Z"));
        assertThat(ReminderSchedule.next(next, zone, study, 64, null, null))
                .isEqualTo(Instant.parse("2026-03-15T06:30:00Z"));
    }
}
