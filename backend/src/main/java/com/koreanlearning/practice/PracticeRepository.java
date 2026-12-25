package com.koreanlearning.practice;

import static com.koreanlearning.practice.PracticeDtos.*;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.common.Page;
import com.koreanlearning.common.Publication;
import com.koreanlearning.user.UserAccount.Level;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class PracticeRepository {
    private static final String SUMMARY = """
            m.id,m.kind,m.title,m.level,m.topic,m.minutes,m.topik_band,m.status,m.version,
            (m.audio_wav IS NOT NULL) AS has_audio,
            jsonb_array_length(m.paragraphs) AS paragraph_count,
            jsonb_array_length(m.questions) AS question_count
            """;
    private static final String ATTEMPT = """
            SELECT id,material_id,material_version,title,questions,answers,started_at,expires_at,submitted_at
            FROM practice_attempts WHERE user_id=:user
            """;

    record Material(StaffSummary metadata, UUID author, String source,
                    List<Paragraph> paragraphs, List<Question> questions) {}
    record Attempt(UUID id, UUID materialId, int materialVersion, String title, List<Question> questions,
                   Map<Integer,Integer> answers, Instant startedAt, Instant expiresAt, Instant submittedAt) {}

    private final JdbcClient jdbc;
    private final ObjectMapper json;

    PracticeRepository(JdbcClient jdbc, ObjectMapper json) {
        this.jdbc = jdbc;
        this.json = json;
    }

    Page<Summary> catalog(UUID user, Kind kind, Level level, Integer band, int page, int size) {
        long offset = Page.offset(page,size);
        String where = """
                WHERE m.kind=:kind AND m.status='PUBLISHED'
                  AND (cast(:level AS text) IS NULL OR m.level=:level)
                  AND (cast(:band AS integer) IS NULL OR m.topik_band=:band)
                """;
        var params = new java.util.HashMap<String,Object>();
        params.put("kind",kind.name());
        params.put("level",level == null ? null : level.name());
        params.put("band",band);
        long total = jdbc.sql("SELECT count(*) FROM practice_materials m " + where)
                .params(params).query(Long.class).single();
        var rows = jdbc.sql("SELECT " + SUMMARY + """
                ,coalesce(p.paragraphs_read,0) AS paragraphs_read
                FROM practice_materials m LEFT JOIN story_progress p
                 ON p.material_id=m.id AND p.user_id=:user AND p.material_version=m.version
                """ + where + " ORDER BY m.title,m.id LIMIT :size OFFSET :offset")
                .params(params).param("user",user).param("size",size).param("offset",offset)
                .query((rs,n) -> summary(rs,rs.getInt("paragraphs_read"))).list();
        return new Page<>(rows,page,size,total);
    }

    Page<StaffSummary> staff(Kind kind, UUID owner, int page, int size) {
        long offset = Page.offset(page,size);
        String where = " WHERE m.kind=:kind AND (cast(:owner AS uuid) IS NULL OR m.author_id=:owner) ";
        long total = jdbc.sql("SELECT count(*) FROM practice_materials m" + where)
                .param("kind",kind.name()).param("owner",owner).query(Long.class).single();
        var rows = jdbc.sql("SELECT " + SUMMARY + " FROM practice_materials m" + where
                + "ORDER BY m.title,m.id LIMIT :size OFFSET :offset")
                .param("kind",kind.name()).param("owner",owner).param("size",size).param("offset",offset)
                .query((rs,n) -> staffSummary(rs,0)).list();
        return new Page<>(rows,page,size,total);
    }

    Optional<Material> material(UUID id, boolean lock) {
        return jdbc.sql("SELECT " + SUMMARY + """
                ,m.author_id,m.source,m.paragraphs,m.questions
                FROM practice_materials m WHERE m.id=:id
                """ + (lock ? " FOR UPDATE" : "")).param("id",id)
                .query((rs,n) -> new Material(staffSummary(rs,0),rs.getObject("author_id",UUID.class),
                        rs.getString("source"),read(rs,"paragraphs",new TypeReference<>() {}),
                        read(rs,"questions",new TypeReference<>() {}))).optional();
    }

    void write(UUID id, UUID author, MaterialWrite input, boolean create) {
        String sql = create ? """
                INSERT INTO practice_materials (id,author_id,kind,title,level,topic,source,minutes,topik_band,paragraphs,questions)
                VALUES (:id,:author,:kind,:title,:level,:topic,:source,:minutes,:band,cast(:paragraphs AS jsonb),cast(:questions AS jsonb))
                """ : """
                UPDATE practice_materials SET title=:title,level=:level,topic=:topic,source=:source,minutes=:minutes,topik_band=:band,
                    audio_wav=CASE WHEN paragraphs=cast(:paragraphs AS jsonb) THEN audio_wav END,
                    paragraphs=cast(:paragraphs AS jsonb),questions=cast(:questions AS jsonb),version=version+1
                WHERE id=:id
                """;
        var statement = jdbc.sql(sql).param("id",id).param("title",input.title().strip())
                .param("level",input.level().name()).param("topic",input.topic().strip())
                .param("source",input.source().strip()).param("minutes",input.minutes()).param("band",input.topikBand())
                .param("paragraphs",writeJson(input.paragraphs())).param("questions",writeJson(input.questions()));
        if (create) statement.param("author",author).param("kind",input.kind().name());
        statement.update();
    }

    void publish(UUID id, Publication status) {
        jdbc.sql("UPDATE practice_materials SET status=:status,version=version+1 WHERE id=:id")
                .param("id",id).param("status",status.name()).update();
    }

    Optional<byte[]> audio(UUID id, int version) {
        return jdbc.sql("""
                SELECT audio_wav FROM practice_materials
                WHERE id=:id AND version=:version AND status='PUBLISHED' AND audio_wav IS NOT NULL
                """).param("id",id).param("version",version).query((rs,n) -> rs.getBytes(1)).optional();
    }

    void audio(UUID id, byte[] data) {
        jdbc.sql("UPDATE practice_materials SET audio_wav=:data,version=version+1 WHERE id=:id")
                .param("id",id).param("data",data).update();
    }

    int progress(UUID user, UUID id, int version) {
        return jdbc.sql("""
                SELECT paragraphs_read FROM story_progress
                WHERE user_id=:user AND material_id=:id AND material_version=:version
                """).param("user",user).param("id",id).param("version",version).query(Integer.class).optional().orElse(0);
    }

    int progress(UUID user, UUID id, int version, int count) {
        return jdbc.sql("""
                INSERT INTO story_progress(user_id,material_id,material_version,paragraphs_read)
                VALUES (:user,:id,:version,:count)
                ON CONFLICT (user_id,material_id) DO UPDATE SET
                    paragraphs_read=CASE WHEN story_progress.material_version=excluded.material_version
                        THEN greatest(story_progress.paragraphs_read,excluded.paragraphs_read) ELSE excluded.paragraphs_read END,
                    material_version=excluded.material_version,updated_at=now()
                RETURNING paragraphs_read
                """).param("user",user).param("id",id).param("version",version).param("count",count)
                .query(Integer.class).single();
    }

    Optional<Attempt> active(UUID user, UUID material) {
        return jdbc.sql(ATTEMPT + " AND material_id=:material AND submitted_at IS NULL FOR UPDATE")
                .param("user",user).param("material",material).query(this::attempt).optional();
    }

    Optional<Attempt> attempt(UUID user, UUID id) {
        return jdbc.sql(ATTEMPT + " AND id=:id FOR UPDATE").param("user",user).param("id",id)
                .query(this::attempt).optional();
    }

    List<Attempt> history(UUID user, UUID material) {
        return jdbc.sql(ATTEMPT + " AND material_id=:material ORDER BY started_at DESC,id LIMIT 20")
                .param("user",user).param("material",material).query(this::attempt).list();
    }

    void start(UUID user, UUID id, Material material, Instant started, Instant expires) {
        var summary = material.metadata();
        jdbc.sql("""
                INSERT INTO practice_attempts(id,user_id,material_id,material_version,title,questions,started_at,expires_at)
                VALUES (:id,:user,:material,:version,:title,cast(:questions AS jsonb),:started,:expires)
                """).param("id",id).param("user",user).param("material",summary.summary().id())
                .param("version",summary.version()).param("title",summary.summary().title())
                .param("questions",writeJson(material.questions())).param("started",time(started)).param("expires",time(expires)).update();
    }

    void choose(UUID id, int question, int option) {
        jdbc.sql("""
                UPDATE practice_attempts SET answers=answers || jsonb_build_object(cast(:question AS text),:option)
                WHERE id=:id
                """).param("id",id).param("question",question).param("option",option).update();
    }

    void submit(UUID id, Instant submitted) {
        jdbc.sql("UPDATE practice_attempts SET submitted_at=:submitted WHERE id=:id")
                .param("id",id).param("submitted",time(submitted)).update();
    }

    private Summary summary(ResultSet rs, int read) throws SQLException {
        return new Summary(rs.getObject("id",UUID.class),Kind.valueOf(rs.getString("kind")),rs.getString("title"),
                Level.valueOf(rs.getString("level")),rs.getString("topic"),rs.getObject("minutes",Integer.class),
                rs.getObject("topik_band",Integer.class),rs.getInt("paragraph_count"),rs.getInt("question_count"),read);
    }

    private StaffSummary staffSummary(ResultSet rs, int read) throws SQLException {
        return new StaffSummary(summary(rs,read),Publication.valueOf(rs.getString("status")),rs.getInt("version"),
                rs.getBoolean("has_audio"));
    }

    private Attempt attempt(ResultSet rs, int row) throws SQLException {
        return new Attempt(rs.getObject("id",UUID.class),rs.getObject("material_id",UUID.class),
                rs.getInt("material_version"),rs.getString("title"),
                read(rs,"questions",new TypeReference<>() {}),read(rs,"answers",new TypeReference<>() {}),
                instant(rs,"started_at"),instant(rs,"expires_at"),instant(rs,"submitted_at"));
    }

    private static OffsetDateTime time(Instant value) {
        return value == null ? null : value.atOffset(java.time.ZoneOffset.UTC);
    }

    private static Instant instant(ResultSet rs, String name) throws SQLException {
        var value = rs.getObject(name,OffsetDateTime.class);
        return value == null ? null : value.toInstant();
    }

    private <T> T read(ResultSet rs, String name, TypeReference<T> type) throws SQLException {
        try { return json.readValue(rs.getString(name),type); }
        catch (JsonProcessingException error) { throw new SQLException("Invalid practice content",error); }
    }

    private String writeJson(Object value) {
        try { return json.writeValueAsString(value); }
        catch (JsonProcessingException error) { throw new IllegalStateException("Cannot write practice content",error); }
    }
}
