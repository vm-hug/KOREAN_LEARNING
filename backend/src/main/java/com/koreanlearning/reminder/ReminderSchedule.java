package com.koreanlearning.reminder;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.time.ZoneId;

final class ReminderSchedule {

    private ReminderSchedule() {}

    static Instant next(Instant now, ZoneId zone, LocalTime time, int weekdays, LocalTime quietStart, LocalTime quietEnd) {
        var day = now.atZone(zone).toLocalDate().minusDays(1);
        Instant earliest = null;
        for (int step=0; step<=8; step++) {
            var date = day.plusDays(step);
            if ((weekdays & (1 << (date.getDayOfWeek().getValue()-1))) == 0) continue;
            var candidate=LocalDateTime.of(date,time);
            if (quietStart!=null && quietEnd!=null) {
                boolean wraps=quietEnd.isBefore(quietStart);
                boolean afterStart=!time.isBefore(quietStart);
                boolean beforeEnd=time.isBefore(quietEnd);
                if (wraps ? afterStart || beforeEnd : afterStart && beforeEnd) {
                    candidate=LocalDateTime.of(wraps && afterStart ? date.plusDays(1) : date,quietEnd);
                }
            }
            Instant scheduled=candidate.atZone(zone).toInstant();
            if (scheduled.isAfter(now) && (earliest==null || scheduled.isBefore(earliest))) earliest=scheduled;
        }
        if (earliest==null) throw new IllegalArgumentException("No enabled weekday");
        return earliest;
    }
}
