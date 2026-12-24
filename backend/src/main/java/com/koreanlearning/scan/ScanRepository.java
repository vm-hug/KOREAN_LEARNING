package com.koreanlearning.scan;

import static com.koreanlearning.scan.ScanDtos.*;

import com.koreanlearning.ai.AiService.Analysis;
import com.koreanlearning.common.Page;
import com.koreanlearning.learning.WordSuggestion;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class ScanRepository {

    private static final RowMapper<Document> DOCUMENT = (rs,n) -> {
        String job = rs.getString("job_kind");
        return new Document(rs.getObject("id",UUID.class),Source.valueOf(rs.getString("source")),
                rs.getString("original_text"),rs.getString("edited_text"),rs.getInt("revision"),
                Status.valueOf(rs.getString("status")),rs.getObject("job_id",UUID.class),
                job == null ? null : Job.valueOf(job),rs.getString("error_code"),rs.getBoolean("history"),
                rs.getObject("retention_at",OffsetDateTime.class).toInstant(),null);
    };
    private static final RowMapper<Candidate> CANDIDATE = (rs,n) -> new Candidate(rs.getObject("id",UUID.class),
            new WordSuggestion(rs.getString("surface"),rs.getString("lemma"),rs.getString("part_of_speech"),
                    rs.getString("meaning_vi"),rs.getString("example_ko"),rs.getString("example_vi")),
            rs.getInt("start_offset"),rs.getInt("end_offset"));

    private final JdbcClient jdbc;

    ScanRepository(JdbcClient jdbc) { this.jdbc=jdbc; }

    UUID create(UUID owner, Source source, String text, boolean history, Instant retention) {
        return jdbc.sql("""
                INSERT INTO scan_documents(owner_id,source,original_text,edited_text,status,history,retention_at)
                VALUES (:owner,:source,:text,:text,'READY',:history,:retention) RETURNING id
                """).param("owner",owner).param("source",source.name()).param("text",text).param("history",history)
                .param("retention",utc(retention)).query(UUID.class).single();
    }

    Optional<Document> find(UUID owner, UUID id, Instant now, boolean lock) {
        return jdbc.sql("""
                SELECT * FROM scan_documents WHERE owner_id=:owner AND id=:id AND retention_at>:now
                """ + (lock ? " FOR UPDATE" : ""))
                .param("owner",owner).param("id",id).param("now",utc(now)).query(DOCUMENT).optional();
    }

    Page<History> history(UUID owner, Instant now, int page, int size) {
        var offset=Page.offset(page,size);
        String where=" FROM scan_documents WHERE owner_id=:owner AND history AND retention_at>:now";
        var items=jdbc.sql("SELECT id,source,status,left(edited_text,120),updated_at,retention_at" + where
                        + " ORDER BY updated_at DESC,id LIMIT :size OFFSET :offset")
                .param("owner",owner).param("now",utc(now)).param("size",size).param("offset",offset).query((rs,n) ->
                        new History(rs.getObject(1,UUID.class),Source.valueOf(rs.getString(2)),Status.valueOf(rs.getString(3)),
                                rs.getString(4),rs.getObject(5,OffsetDateTime.class).toInstant(),
                                rs.getObject(6,OffsetDateTime.class).toInstant())).list();
        long total=jdbc.sql("SELECT count(*)" + where).param("owner",owner).param("now",utc(now)).query(Long.class).single();
        return new Page<>(items,page,size,total);
    }

    void edit(UUID id, String text) {
        jdbc.sql("""
                UPDATE scan_documents SET edited_text=:text,revision=revision+1,status='READY',job_id=NULL,job_kind=NULL,
                    error_code=NULL,updated_at=now() WHERE id=:id
                """).param("id",id).param("text",text).update();
        jdbc.sql("DELETE FROM scan_results WHERE document_id=:id").param("id",id).update();
    }

    void start(UUID id, UUID job, Job kind) {
        jdbc.sql("""
                UPDATE scan_documents SET status='PROCESSING',job_id=:job,job_kind=:kind,error_code=NULL,updated_at=now()
                WHERE id=:id
                """).param("id",id).param("job",job).param("kind",kind.name()).update();
    }

    void finishOcr(UUID id, UUID job, String text) {
        jdbc.sql("""
                UPDATE scan_documents SET original_text=:text,edited_text=:text,status='READY',job_id=NULL,job_kind=NULL,
                    error_code=NULL,updated_at=now() WHERE id=:id AND job_id=:job
                """).param("id",id).param("job",job).param("text",text).update();
    }

    boolean finishAnalysis(UUID id, UUID job) {
        return jdbc.sql("""
                UPDATE scan_documents SET status='READY',job_id=NULL,job_kind=NULL,error_code=NULL,updated_at=now()
                WHERE id=:id AND job_id=:job
                """).param("id",id).param("job",job).update() > 0;
    }

    void fail(UUID id, UUID job, String code) {
        jdbc.sql("""
                UPDATE scan_documents SET status='FAILED',error_code=:code,job_id=NULL,job_kind=NULL,updated_at=now()
                WHERE id=:id AND job_id=:job
                """).param("id",id).param("job",job).param("code",code).update();
    }

    Optional<Result> result(UUID id, int revision) {
        return jdbc.sql("SELECT id,translation_vi,provider,model FROM scan_results WHERE document_id=:id AND revision=:rev")
                .param("id",id).param("rev",revision).query((rs,n) ->
                        new Result(rs.getObject(1,UUID.class),rs.getString(2),rs.getString(3),rs.getString(4),java.util.List.of()))
                .optional().map(row -> {
                    var candidates=jdbc.sql("SELECT * FROM scan_candidates WHERE result_id=:id ORDER BY start_offset,end_offset")
                            .param("id",row.id()).query(CANDIDATE).list();
                    return new Result(row.id(),row.translationVi(),row.provider(),row.model(),candidates);
                });
    }

    void saveAnalysis(UUID id, int rev, Analysis analysis) {
        UUID result=jdbc.sql("""
                INSERT INTO scan_results(document_id,revision,translation_vi,provider,model)
                VALUES (:doc,:rev,:translation,:provider,:model) RETURNING id
                """).param("doc",id).param("rev",rev).param("translation",analysis.translationVi())
                .param("provider",analysis.provider()).param("model",analysis.model()).query(UUID.class).single();
        for (var token : analysis.tokens()) add(result,token.word(),token.startOffset(),token.endOffset());
    }

    Candidate add(UUID result, WordSuggestion word, int start, int end) {
        return params(jdbc.sql("""
                INSERT INTO scan_candidates(result_id,surface,lemma,part_of_speech,meaning_vi,example_ko,example_vi,start_offset,end_offset)
                VALUES (:result,:surface,:lemma,:pos,:meaning,:ko,:vi,:start,:end)
                ON CONFLICT (result_id,start_offset,end_offset) DO UPDATE SET surface=scan_candidates.surface
                RETURNING *
                """),word).param("result",result).param("start",start).param("end",end).query(CANDIDATE).single();
    }

    Candidate update(UUID id, WordSuggestion word) {
        return params(jdbc.sql("""
                UPDATE scan_candidates SET surface=:surface,lemma=:lemma,part_of_speech=:pos,meaning_vi=:meaning,
                    example_ko=:ko,example_vi=:vi WHERE id=:id RETURNING *
                """),word).param("id",id).query(CANDIDATE).single();
    }

    private JdbcClient.StatementSpec params(JdbcClient.StatementSpec query, WordSuggestion word) {
        return query.param("surface",word.surface()).param("lemma",word.lemma()).param("pos",word.pos())
                .param("meaning",word.meaningVi()).param("ko",word.exampleKo()).param("vi",word.exampleVi());
    }

    void delete(UUID id) {
        jdbc.sql("DELETE FROM scan_documents WHERE id=:id").param("id",id).update();
        jdbc.sql("DELETE FROM learning_imports WHERE source_id=:id").param("id",id).update();
    }

    void expire(Instant now, Instant cutoff) {
        jdbc.sql("""
                UPDATE scan_documents SET status='FAILED',error_code='SCAN_INTERRUPTED',job_id=NULL,job_kind=NULL,
                    updated_at=now() WHERE status='PROCESSING' AND updated_at<:cutoff
                """).param("cutoff",utc(cutoff)).update();
        jdbc.sql("""
                WITH expired AS (DELETE FROM scan_documents WHERE retention_at<=:now RETURNING id,owner_id)
                DELETE FROM learning_imports i USING expired e WHERE i.source_id=e.id AND i.owner_id=e.owner_id
                """).param("now",utc(now)).update();
    }

    private OffsetDateTime utc(Instant value) { return value.atOffset(ZoneOffset.UTC); }
}
