package com.koreanlearning.admin;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class AdminDashboardRepository {
    private static final String DAILY_ACTIVITY = """
            WITH events AS (
                SELECT user_id, reviewed_at AS occurred_at, duration_ms AS study_ms, 1 AS reviews, 0 AS submissions
                FROM review_logs WHERE reviewed_at >= :start AND reviewed_at <= :now
                UNION ALL
                SELECT user_id, submitted_at, 0, 0, 1 FROM exercise_attempts
                WHERE submitted_at >= :start AND submitted_at <= :now
                UNION ALL
                SELECT user_id, completed_at, 0, 0, 1 FROM writing_attempts
                WHERE completed_at >= :start AND completed_at <= :now
                UNION ALL
                SELECT user_id, submitted_at, 0, 0, 1 FROM quiz_attempts
                WHERE submitted_at >= :start AND submitted_at <= :now
                UNION ALL
                SELECT user_id, submitted_at, 0, 0, 1 FROM practice_attempts
                WHERE submitted_at >= :start AND submitted_at <= :now
            ), daily AS (
                SELECT e.user_id, CAST(e.occurred_at AT TIME ZONE :timezone AS date) AS day,
                    sum(e.study_ms) AS study_ms, sum(e.reviews) AS reviews, sum(e.submissions) AS submissions,
                    sum(e.study_ms) >= s.daily_minutes_goal * 60000 AS met_goal
                FROM events e JOIN users u ON u.id=e.user_id
                JOIN user_settings s ON s.user_id=e.user_id
                WHERE u.role='USER' AND u.status='ACTIVE'
                GROUP BY e.user_id, day, s.daily_minutes_goal
            )
            """;

    record Totals(LocalDate date, long activeLearners, long learnersMeetingGoal, long activeLearnerDays,
                  long goalLearnerDays, long studySeconds, long reviews, long submissions) {
        AdminDashboard.Day toDay() {
            return new AdminDashboard.Day(date, activeLearners, learnersMeetingGoal,
                    studySeconds, reviews, submissions);
        }

        AdminDashboard.Overview toOverview() {
            return new AdminDashboard.Overview(activeLearners, learnersMeetingGoal, activeLearnerDays,
                    goalLearnerDays, studySeconds, reviews, submissions);
        }
    }

    private final JdbcClient jdbc;

    AdminDashboardRepository(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    List<Totals> totals(OffsetDateTime start, OffsetDateTime now, String timezone) {
        return statement("""
                SELECT day, count(DISTINCT user_id) AS active_learners,
                    count(DISTINCT user_id) FILTER (WHERE met_goal) AS learners_meeting_goal,
                    count(*) AS active_learner_days, count(*) FILTER (WHERE met_goal) AS goal_learner_days,
                    coalesce(sum(study_ms),0)::bigint / 1000 AS study_seconds,
                    coalesce(sum(reviews),0) AS reviews, coalesce(sum(submissions),0) AS submissions
                FROM daily GROUP BY GROUPING SETS ((day), ())
                """, start, now, timezone).query((rs, row) -> new Totals(
                        rs.getObject("day", LocalDate.class), rs.getLong("active_learners"),
                        rs.getLong("learners_meeting_goal"), rs.getLong("active_learner_days"),
                        rs.getLong("goal_learner_days"), rs.getLong("study_seconds"),
                        rs.getLong("reviews"), rs.getLong("submissions"))).list();
    }

    List<AdminDashboard.Learner> ranking(OffsetDateTime start, OffsetDateTime now, String timezone,
                                         int size, long offset) {
        return statement("""
                SELECT d.user_id, u.display_name, u.email, s.daily_minutes_goal,
                    count(*) AS active_days, count(*) FILTER (WHERE d.met_goal) AS goal_days,
                    sum(d.study_ms)::bigint AS study_ms, sum(d.reviews) AS reviews,
                    sum(d.submissions) AS submissions, max(d.day) AS last_active_on
                FROM daily d JOIN users u ON u.id=d.user_id JOIN user_settings s ON s.user_id=d.user_id
                GROUP BY d.user_id, u.display_name, u.email, s.daily_minutes_goal
                ORDER BY goal_days DESC, active_days DESC, study_ms DESC, d.user_id
                LIMIT :size OFFSET :offset
                """, start, now, timezone).param("size", size).param("offset", offset)
                .query((rs, row) -> new AdminDashboard.Learner(
                        rs.getObject("user_id", UUID.class), rs.getString("display_name"), rs.getString("email"),
                        rs.getInt("daily_minutes_goal"), rs.getLong("active_days"), rs.getLong("goal_days"),
                        rs.getLong("study_ms") / 1000, rs.getLong("reviews"), rs.getLong("submissions"),
                        rs.getObject("last_active_on", LocalDate.class))).list();
    }

    private JdbcClient.StatementSpec statement(String query, OffsetDateTime start, OffsetDateTime now,
                                                String timezone) {
        return jdbc.sql(DAILY_ACTIVITY + query).param("start", start).param("now", now).param("timezone", timezone);
    }
}
