package com.koreanlearning.reminder;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.LocalTime;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class ReminderRepository {

    record Preferences(boolean enabled, ZoneId zone, LocalTime quietStart, LocalTime quietEnd) {}
    record Schedule(UUID id, UUID user, LocalTime time, int days, boolean enabled, Instant next, ZoneId zone,
                    LocalTime quietStart, LocalTime quietEnd) {}
    record Due(Schedule schedule, Preferences preferences) {}
    record Notification(UUID id, UUID user, Instant when, String status) {}
    record Token(UUID id, String value) {}

    private static final RowMapper<Schedule> SCHEDULE=(rs,n) -> readSchedule(rs);
    private static final RowMapper<Notification> NOTICE=(rs,n) -> new Notification(rs.getObject("id",UUID.class),
            rs.getObject("user_id",UUID.class),instant(rs,"occurrence_at"),rs.getString("status"));

    private final JdbcClient jdbc;
    ReminderRepository(JdbcClient jdbc) { this.jdbc=jdbc; }

    Preferences preferences(UUID user, boolean lock) {
        return jdbc.sql("""
                SELECT reminders_enabled,timezone,quiet_start,quiet_end
                FROM user_settings WHERE user_id=:user
                """ + (lock ? " FOR UPDATE" : "")).param("user",user).query((rs,n) -> new Preferences(rs.getBoolean(1),
                        ZoneId.of(rs.getString(2)),rs.getObject(3,LocalTime.class),rs.getObject(4,LocalTime.class))).single();
    }

    void updatePreferences(UUID user, Preferences preference) {
        jdbc.sql("""
                UPDATE user_settings SET reminders_enabled=:enabled,quiet_start=:start,quiet_end=:end WHERE user_id=:user
                """).param("user",user).param("enabled",preference.enabled()).param("start",preference.quietStart())
                .param("end",preference.quietEnd()).update();
    }

    List<Schedule> list(UUID user) {
        return jdbc.sql("SELECT * FROM study_reminders WHERE user_id=:user ORDER BY local_time,id")
                .param("user",user).query(SCHEDULE).list();
    }

    Optional<Schedule> byId(UUID user, UUID id, boolean lock) {
        return jdbc.sql("SELECT * FROM study_reminders WHERE user_id=:user AND id=:id" + (lock ? " FOR UPDATE" : ""))
                .param("user",user).param("id",id).query(SCHEDULE).optional();
    }

    void insert(Schedule schedule) {
        bind(jdbc.sql("""
                INSERT INTO study_reminders(id,user_id,local_time,weekdays,timezone,quiet_start,quiet_end,enabled,next_run_at)
                VALUES (:id,:user,:time,:days,:zone,:start,:end,:enabled,:next)
                """),schedule).update();
    }

    void update(Schedule schedule) {
        bind(jdbc.sql("""
                UPDATE study_reminders SET local_time=:time,weekdays=:days,timezone=:zone,quiet_start=:start,
                    quiet_end=:end,enabled=:enabled,next_run_at=:next WHERE id=:id AND user_id=:user
                """),schedule).update();
    }

    void remove(UUID user, UUID id) {
        jdbc.sql("DELETE FROM study_reminders WHERE user_id=:user AND id=:id").param("user",user).param("id",id).update();
    }

    private JdbcClient.StatementSpec bind(JdbcClient.StatementSpec sql, Schedule value) {
        return sql.param("id",value.id()).param("user",value.user()).param("time",value.time())
                .param("days",value.days()).param("zone",value.zone().getId()).param("start",value.quietStart())
                .param("end",value.quietEnd()).param("enabled",value.enabled()).param("next",utc(value.next()));
    }

    List<Due> due(Instant now) {
        return jdbc.sql("""
                SELECT r.*, s.timezone AS current_zone,s.quiet_start AS current_start,s.quiet_end AS current_end
                FROM study_reminders r JOIN user_settings s ON s.user_id=r.user_id
                JOIN users u ON u.id=r.user_id
                WHERE u.status='ACTIVE' AND r.enabled AND s.reminders_enabled AND (
                    r.timezone<>s.timezone OR r.quiet_start IS DISTINCT FROM s.quiet_start
                    OR r.quiet_end IS DISTINCT FROM s.quiet_end OR r.next_run_at IS NULL OR r.next_run_at<=:now)
                ORDER BY r.next_run_at NULLS FIRST,r.id LIMIT 50 FOR UPDATE OF r SKIP LOCKED
                """).param("now",utc(now)).query((rs,n) -> new Due(readSchedule(rs),new Preferences(true,
                       ZoneId.of(rs.getString("current_zone")),rs.getObject("current_start",LocalTime.class),
                       rs.getObject("current_end",LocalTime.class)))).list();
    }

    void logOccurrence(Schedule schedule, Instant now) {
        jdbc.sql("""
                INSERT INTO study_notifications(user_id,reminder_id,occurrence_key,occurrence_at,status,updated_at)
                VALUES (:user,:id,:key,:occurrence,'PENDING',:now)
                ON CONFLICT (occurrence_key) DO NOTHING
                """).param("user",schedule.user()).param("id",schedule.id())
                .param("key",schedule.id()+"@"+schedule.next()).param("occurrence",utc(schedule.next()))
                .param("now",utc(now)).update();
    }

    List<Notification> claim(Instant now) {
        return jdbc.sql("""
                WITH next_batch AS (
                  SELECT id FROM study_notifications WHERE status='PENDING'
                  ORDER BY occurrence_at,id LIMIT 20 FOR UPDATE SKIP LOCKED
                )
                UPDATE study_notifications n SET status='SENDING',updated_at=:now
                FROM next_batch b WHERE n.id=b.id RETURNING n.*
                """).param("now",utc(now)).query(NOTICE).list();
    }

    boolean canDeliver(UUID id) {
        return jdbc.sql("""
                SELECT EXISTS (
                  SELECT 1 FROM study_notifications n JOIN study_reminders r ON r.id=n.reminder_id
                  JOIN user_settings s ON s.user_id=n.user_id JOIN users u ON u.id=n.user_id
                  WHERE n.id=:id AND n.status='SENDING' AND r.enabled AND s.reminders_enabled AND u.status='ACTIVE')
                """).param("id",id).query(Boolean.class).single();
    }

    void mark(UUID id, String status, Instant now) {
        jdbc.sql("""
                UPDATE study_notifications SET status=:status,updated_at=:now,
                    sent_at=CASE WHEN :status IN ('SENT','PARTIAL') THEN :now ELSE NULL END
                WHERE id=:id AND status='SENDING'
                """).param("id",id).param("status",status).param("now",utc(now)).update();
    }

    void expireClaims(Instant before, Instant now) {
        jdbc.sql("UPDATE study_notifications SET status='FAILED',updated_at=:now WHERE status='SENDING' AND updated_at<:before")
                .param("before",utc(before)).param("now",utc(now)).update();
    }

    List<Notification> inbox(UUID user) {
        return jdbc.sql("""
                SELECT * FROM study_notifications WHERE user_id=:user AND status <> 'SKIPPED'
                ORDER BY occurrence_at DESC,id DESC LIMIT 30
                """).param("user",user).query(NOTICE).list();
    }

    UUID register(UUID user, String token, String platform, Instant now) {
        return jdbc.sql("""
                INSERT INTO user_devices(user_id,fcm_token,platform,last_seen_at)
                VALUES (:user,:token,:platform,:now)
                ON CONFLICT (fcm_token) DO UPDATE SET user_id=excluded.user_id,platform=excluded.platform,
                    last_seen_at=excluded.last_seen_at,active=true
                RETURNING id
                """).param("user",user).param("token",token).param("platform",platform).param("now",utc(now))
                .query(UUID.class).single();
    }

    List<Token> tokens(UUID user, Instant cutoff) {
        return jdbc.sql("""
                SELECT id,fcm_token FROM user_devices WHERE user_id=:user AND active AND last_seen_at>=:cutoff
                ORDER BY last_seen_at DESC LIMIT 20
                """).param("user",user).param("cutoff",utc(cutoff))
                .query((rs,n) -> new Token(rs.getObject(1,UUID.class),rs.getString(2))).list();
    }

    void deactivate(UUID user, UUID id) {
        jdbc.sql("UPDATE user_devices SET active=false WHERE user_id=:user AND id=:id")
                .param("user",user).param("id",id).update();
    }

    private static Schedule readSchedule(ResultSet rs) throws SQLException {
        return new Schedule(rs.getObject("id",UUID.class),rs.getObject("user_id",UUID.class),
                rs.getObject("local_time",LocalTime.class),rs.getInt("weekdays"),rs.getBoolean("enabled"),
                instant(rs,"next_run_at"),ZoneId.of(rs.getString("timezone")),rs.getObject("quiet_start",LocalTime.class),
                rs.getObject("quiet_end",LocalTime.class));
    }

    private static OffsetDateTime utc(Instant value) { return value==null ? null : value.atOffset(ZoneOffset.UTC); }
    private static Instant instant(ResultSet rs,String field) throws SQLException {
        var date=rs.getObject(field,OffsetDateTime.class);
        return date==null ? null : date.toInstant();
    }
}
