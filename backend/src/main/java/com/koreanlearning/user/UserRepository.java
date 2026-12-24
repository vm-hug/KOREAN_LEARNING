package com.koreanlearning.user;

import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class UserRepository {

    private static final RowMapper<UserAccount> ACCOUNT_ROW = (rs, row) -> new UserAccount(
            rs.getObject("id", UUID.class), rs.getString("firebase_uid"), rs.getString("email"),
            rs.getString("display_name"), UserAccount.Role.valueOf(rs.getString("role")),
            UserAccount.Status.valueOf(rs.getString("status")),
            rs.getString("level") == null ? null : UserAccount.Level.valueOf(rs.getString("level")),
            rs.getObject("avatar_media_id", UUID.class), rs.getObject("created_at", OffsetDateTime.class).toInstant());
    private static final String SEARCH = """
            WHERE strpos(lower(coalesce(email, '')), lower(:q)) > 0
               OR strpos(lower(coalesce(display_name, '')), lower(:q)) > 0
            """;

    private final JdbcClient jdbc;

    UserRepository(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    UserAccount sync(FirebaseIdentity identity) {
        return jdbc.sql("""
                INSERT INTO users (firebase_uid, email) VALUES (:uid, :email)
                ON CONFLICT (firebase_uid) DO UPDATE SET email = excluded.email
                RETURNING *
                """).param("uid", identity.uid()).param("email", identity.email()).query(ACCOUNT_ROW).single();
    }

    Optional<UserAccount> findByUid(String uid) {
        return jdbc.sql("SELECT * FROM users WHERE firebase_uid = :uid").param("uid", uid)
                .query(ACCOUNT_ROW).optional();
    }

    Optional<UserAccount> findById(UUID id) {
        return jdbc.sql("SELECT * FROM users WHERE id = :id").param("id", id).query(ACCOUNT_ROW).optional();
    }

    void ensureSettings(UUID id) {
        jdbc.sql("INSERT INTO user_settings (user_id) VALUES (:id) ON CONFLICT DO NOTHING").param("id", id).update();
    }

    UserAccount updateProfile(UUID id, String name, UserAccount.Level level) {
        return jdbc.sql("""
                UPDATE users SET display_name = coalesce(:name, display_name), level = coalesce(:level, level),
                    updated_at = now()
                WHERE id = :id RETURNING *
                """).param("id", id).param("name", name).param("level", level == null ? null : level.name())
                .query(ACCOUNT_ROW).single();
    }

    UserSettings settings(UUID id) {
        return jdbc.sql("SELECT * FROM user_settings WHERE user_id = :id").param("id", id)
                .query((rs, row) -> new UserSettings(rs.getInt("daily_new_limit"), rs.getInt("daily_minutes_goal"),
                        rs.getString("timezone"), rs.getString("locale"), rs.getBoolean("reminders_enabled")))
                .single();
    }

    UserSettings updateSettings(UUID id, Integer newLimit, Integer minutes, String timezone, Boolean reminders) {
        return jdbc.sql("""
                UPDATE user_settings SET daily_new_limit = coalesce(:newLimit, daily_new_limit),
                    daily_minutes_goal = coalesce(:minutes, daily_minutes_goal),
                    timezone = coalesce(:timezone, timezone),
                    reminders_enabled = coalesce(:reminders, reminders_enabled)
                WHERE user_id = :id RETURNING *
                """).param("id", id).param("newLimit", newLimit).param("minutes", minutes)
                .param("timezone", timezone).param("reminders", reminders)
                .query((rs, row) -> new UserSettings(rs.getInt("daily_new_limit"), rs.getInt("daily_minutes_goal"),
                        rs.getString("timezone"), rs.getString("locale"), rs.getBoolean("reminders_enabled")))
                .single();
    }

    void setAvatar(UUID userId, UUID mediaId) {
        jdbc.sql("UPDATE users SET avatar_media_id = :mediaId, updated_at = now() WHERE id = :userId")
                .param("userId", userId).param("mediaId", mediaId).update();
    }

    boolean isAvatarInUse(UUID mediaId) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM users WHERE avatar_media_id = :mediaId)")
                .param("mediaId", mediaId).query(Boolean.class).single();
    }

    Page<UserAccount> search(String query, int page, int size) {
        long offset = Page.offset(page, size);
        long total = jdbc.sql("SELECT count(*) FROM users " + SEARCH).param("q", query).query(Long.class).single();
        List<UserAccount> items = jdbc.sql("""
                SELECT * FROM users
                """ + SEARCH + "ORDER BY created_at DESC, id DESC LIMIT :size OFFSET :offset")
                .param("q", query).param("size", size).param("offset", offset).query(ACCOUNT_ROW).list();
        return new Page<>(items, page, size, total);
    }

    void lockRoleChanges() {
        jdbc.sql("SELECT pg_advisory_xact_lock(845731860)").query((rs, row) -> true).single();
    }

    long activeAdminCount() {
        return jdbc.sql("SELECT count(*) FROM users WHERE role = 'ADMIN' AND status = 'ACTIVE'")
                .query(Long.class).single();
    }

    UserAccount updateAccess(UUID id, UserAccount.Role role, UserAccount.Status status) {
        return jdbc.sql("""
                UPDATE users SET role = :role, status = :status, updated_at = now() WHERE id = :id RETURNING *
                """).param("id", id).param("role", role.name()).param("status", status.name())
                .query(ACCOUNT_ROW).single();
    }
}
