package com.koreanlearning.admin;

import com.koreanlearning.common.Page;
import com.koreanlearning.common.Publication;
import com.koreanlearning.user.UserAccount;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

@Service
public class AdminAudit {

    public enum Content { WORD, DECK, GRAMMAR, EXERCISE, STORY, TOPIK }

    private final JdbcClient jdbc;

    AdminAudit(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    void record(UUID actorId, String action, UserAccount before, UserAccount after) {
        jdbc.sql("""
                INSERT INTO audit_logs (actor_id, action, entity_type, entity_id, metadata)
                VALUES (:actor, :action, 'USER', :target, jsonb_build_object(
                    'previousRole', cast(:previousRole as text), 'role', cast(:role as text),
                    'previousStatus', cast(:previousStatus as text), 'status', cast(:status as text)))
                """).param("actor", actorId).param("action", action).param("target", after.id())
                .param("previousRole", before == null ? null : before.role().name()).param("role", after.role().name())
                .param("previousStatus", before == null ? null : before.status().name()).param("status", after.status().name())
                .update();
    }

    public void recordPublication(UUID actorId, Content content, UUID id, Publication before, Publication after) {
        jdbc.sql("""
                INSERT INTO audit_logs (actor_id, action, entity_type, entity_id, metadata)
                VALUES (:actor, 'CHANGE_PUBLICATION', :entity, :target, jsonb_build_object(
                    'previousStatus', cast(:previousStatus as text), 'status', cast(:status as text)))
                """).param("actor", actorId).param("entity", content.name()).param("target", id)
                .param("previousStatus", before.name()).param("status", after.name()).update();
    }

    public void recordCommerce(UUID actor, String action, String entity, UUID id) {
        jdbc.sql("""
                INSERT INTO audit_logs(actor_id,action,entity_type,entity_id)
                VALUES (:actor,:action,:entity,:id)
                """).param("actor",actor).param("action",action).param("entity",entity).param("id",id).update();
    }

    Page<AuditEvent> list(int page, int size) {
        long offset = Page.offset(page, size);
        long total = jdbc.sql("SELECT count(*) FROM audit_logs").query(Long.class).single();
        var items = jdbc.sql("""
                SELECT id, actor_id, action, entity_type, entity_id, occurred_at,
                    metadata->>'previousRole' AS previous_role, metadata->>'role' AS new_role,
                    metadata->>'previousStatus' AS previous_status, metadata->>'status' AS new_status
                FROM audit_logs ORDER BY occurred_at DESC, id DESC LIMIT :size OFFSET :offset
                """).param("size", size).param("offset", offset).query((rs, row) -> new AuditEvent(
                rs.getObject("id", UUID.class), rs.getObject("actor_id", UUID.class), rs.getString("action"),
                rs.getString("entity_type"), rs.getObject("entity_id", UUID.class),
                rs.getObject("occurred_at", OffsetDateTime.class).toInstant(), rs.getString("previous_role"),
                rs.getString("new_role"), rs.getString("previous_status"), rs.getString("new_status"))).list();
        return new Page<>(items, page, size, total);
    }

    record AuditEvent(UUID id, UUID actorId, String action, String entityType, UUID entityId, Instant occurredAt,
                      String previousRole, String role, String previousStatus, String status) {}
}
