package com.koreanlearning.ai;

import static com.koreanlearning.ai.TutorDtos.*;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.common.Page;
import com.koreanlearning.learning.WordSuggestion;
import com.koreanlearning.user.UserAccount.Level;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class TutorRepository {
    record State(Conversation conversation, UUID activeRequest, UUID attemptId, Instant startedAt) {}

    private final JdbcClient jdbc;
    private final ObjectMapper json;

    TutorRepository(JdbcClient jdbc, ObjectMapper json) { this.jdbc=jdbc; this.json=json; }

    Page<Conversation> list(UUID owner, Instant now, int page, int size) {
        long offset=Page.offset(page,size);
        String where=" FROM ai_conversations WHERE owner_id=:owner AND retention_at>:now";
        var items=jdbc.sql("SELECT *" + where + " ORDER BY updated_at DESC,id LIMIT :size OFFSET :offset")
                .param("owner",owner).param("now",utc(now)).param("size",size).param("offset",offset)
                .query((rs,n) -> conversation(rs)).list();
        long total=jdbc.sql("SELECT count(*)" + where).param("owner",owner).param("now",utc(now)).query(Long.class).single();
        return new Page<>(items,page,size,total);
    }

    Optional<State> get(UUID owner, UUID id, Instant now, boolean lock) {
        return jdbc.sql("SELECT * FROM ai_conversations WHERE owner_id=:owner AND id=:id AND retention_at>:now"
                        + (lock ? " FOR UPDATE" : ""))
                .param("owner",owner).param("id",id).param("now",utc(now))
                .query((rs,n) -> new State(conversation(rs),rs.getObject("active_request",UUID.class),
                        rs.getObject("attempt_id",UUID.class),instant(rs,"started_at"))).optional();
    }

    UUID create(UUID owner, Create input, String title, Instant retention) {
        return jdbc.sql("""
                INSERT INTO ai_conversations(owner_id,title,level,scenario,retention_at)
                VALUES (:owner,:title,:level,:scenario,:retention) RETURNING id
                """).param("owner",owner).param("title",title).param("level",input.level().name())
                .param("scenario",input.scenario().name()).param("retention",utc(retention)).query(UUID.class).single();
    }

    void rename(UUID id, String title, Instant retention) {
        jdbc.sql("UPDATE ai_conversations SET title=:title,updated_at=now(),retention_at=:retention WHERE id=:id")
                .param("id",id).param("title",title).param("retention",utc(retention)).update();
    }

    List<Message> messages(UUID id) {
        return jdbc.sql("""
                SELECT * FROM (SELECT * FROM ai_messages WHERE conversation_id=:id
                    ORDER BY created_at DESC,id DESC LIMIT 60) recent ORDER BY created_at,id
                """).param("id",id).query((rs,n) -> message(rs)).list();
    }

    List<AiService.TutorLine> context(UUID id) {
        return jdbc.sql("""
                SELECT role,left(body,1200) AS body FROM (
                    SELECT role,body,created_at,id FROM ai_messages WHERE conversation_id=:id AND status='READY'
                    ORDER BY created_at DESC,id DESC LIMIT 8
                ) recent ORDER BY created_at,id
                """).param("id",id).query((rs,n) -> new AiService.TutorLine(rs.getString(1),rs.getString(2))).list();
    }

    Optional<Message> turn(UUID id, UUID request, String role) {
        return jdbc.sql("SELECT * FROM ai_messages WHERE conversation_id=:id AND request_id=:request AND role=:role")
                .param("id",id).param("request",request).param("role",role).query((rs,n) -> message(rs)).optional();
    }

    Optional<Message> message(UUID id, UUID message) {
        return jdbc.sql("SELECT * FROM ai_messages WHERE conversation_id=:id AND id=:message AND role='TUTOR'")
                .param("id",id).param("message",message).query((rs,n) -> message(rs)).optional();
    }

    void claim(UUID id, UUID request, UUID attempt, String text, Instant now, Instant retention) {
        jdbc.sql("""
                UPDATE ai_conversations SET active_request=:request,attempt_id=:attempt,started_at=:now,
                    retention_at=:retention,updated_at=:now WHERE id=:id
                """).param("id",id).param("request",request).param("attempt",attempt).param("now",utc(now))
                .param("retention",utc(retention)).update();
        jdbc.sql("""
                INSERT INTO ai_messages(conversation_id,request_id,role,body,status)
                VALUES (:id,:request,'USER',:text,'PENDING')
                ON CONFLICT (conversation_id,request_id,role) DO UPDATE SET status='PENDING',error_code=NULL
                """).param("id",id).param("request",request).param("text",text).update();
    }

    boolean finish(UUID id, UUID attempt, UUID request, AiService.TutorReply reply, String error) {
        int changed=jdbc.sql("""
                UPDATE ai_conversations SET active_request=NULL,attempt_id=NULL,started_at=NULL,updated_at=now()
                WHERE id=:id AND attempt_id=:attempt
                """).param("id",id).param("attempt",attempt).update();
        if (changed==0) return false;
        jdbc.sql("""
                UPDATE ai_messages SET status=:status,error_code=:error
                WHERE conversation_id=:id AND request_id=:request AND role='USER'
                """).param("id",id).param("request",request).param("error",error)
                .param("status",reply == null ? "FAILED" : "READY").update();
        if (reply != null) {
            jdbc.sql("""
                    INSERT INTO ai_messages(conversation_id,request_id,role,body,suggestions,provider,model,status)
                    VALUES (:id,:request,'TUTOR',:text,cast(:suggestions as jsonb),:provider,:model,'READY')
                    """).param("id",id).param("request",request).param("text",reply.reply())
                    .param("suggestions",json.valueToTree(reply.suggestions()).toString())
                    .param("provider",reply.provider()).param("model",reply.model()).update();
        }
        return true;
    }

    void delete(UUID id) {
        jdbc.sql("DELETE FROM ai_conversations WHERE id=:id").param("id",id).update();
        jdbc.sql("DELETE FROM learning_imports WHERE source_id=:id").param("id",id).update();
    }

    void expire(Instant now, Instant cutoff, Instant usageCutoff) {
        jdbc.sql("""
                WITH old AS (
                    SELECT id,active_request FROM ai_conversations WHERE started_at<:cutoff FOR UPDATE SKIP LOCKED
                ), reset AS (
                    UPDATE ai_conversations c SET active_request=NULL,attempt_id=NULL,started_at=NULL
                    FROM old WHERE c.id=old.id RETURNING c.id,old.active_request
                )
                UPDATE ai_messages m SET status='FAILED',error_code='AI_INTERRUPTED'
                FROM reset r WHERE m.conversation_id=r.id AND m.request_id=r.active_request AND m.status='PENDING'
                """).param("cutoff",utc(cutoff)).update();
        jdbc.sql("""
                WITH expired AS (DELETE FROM ai_conversations WHERE retention_at<=:now RETURNING id,owner_id)
                DELETE FROM learning_imports i USING expired e WHERE i.source_id=e.id AND i.owner_id=e.owner_id
                """).param("now",utc(now)).update();
        jdbc.sql("""
                UPDATE ai_usage_logs SET status='FAILED',error_code='AI_INTERRUPTED'
                WHERE status='RUNNING' AND occurred_at<:cutoff
                """).param("cutoff",utc(cutoff)).update();
        jdbc.sql("DELETE FROM ai_usage_logs WHERE occurred_at<:cutoff").param("cutoff",utc(usageCutoff)).update();
        jdbc.sql("DELETE FROM ai_quota_counters WHERE day<:cutoff")
                .param("cutoff",usageCutoff.atOffset(ZoneOffset.UTC).toLocalDate()).update();
    }

    private Conversation conversation(java.sql.ResultSet rs) throws java.sql.SQLException {
        return new Conversation(rs.getObject("id",UUID.class),rs.getString("title"),Level.valueOf(rs.getString("level")),
                Scenario.valueOf(rs.getString("scenario")),instant(rs,"updated_at"),instant(rs,"retention_at"));
    }

    private Message message(java.sql.ResultSet rs) throws java.sql.SQLException {
        var stored=rs.getString("suggestions");
        List<WordSuggestion> words=List.of();
        if (stored!=null) {
            try {
                words=json.readValue(stored,new TypeReference<List<WordSuggestion>>() {});
            } catch (JsonProcessingException error) {
                throw new IllegalStateException("Invalid stored tutor terms",error);
            }
        }
        return new Message(rs.getObject("id",UUID.class),rs.getObject("request_id",UUID.class),rs.getString("role"),
                rs.getString("body"),words,rs.getString("provider"),rs.getString("model"),
                Status.valueOf(rs.getString("status")),rs.getString("error_code"),instant(rs,"created_at"));
    }

    private static OffsetDateTime utc(Instant instant) { return instant.atOffset(ZoneOffset.UTC); }

    private static Instant instant(java.sql.ResultSet rs, String col) throws java.sql.SQLException {
        OffsetDateTime value=rs.getObject(col,OffsetDateTime.class);
        return value == null ? null : value.toInstant();
    }
}
