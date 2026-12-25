package com.koreanlearning.vocabulary;

import static com.koreanlearning.vocabulary.WordDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.common.Publication;
import com.koreanlearning.user.UserAccount.Level;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class VocabularyRepository {

    private static final String MATCH = """
            WHERE %s
              AND (:level = '' OR w.level = :level)
              AND (:pos = '' OR w.pos = :pos)
              AND (cast(:category AS uuid) IS NULL OR EXISTS (
                SELECT 1 FROM word_categories wc WHERE wc.word_id = w.id AND wc.category_id = :category))
              AND (NOT :onlyFavorites OR f.word_id IS NOT NULL)
              AND (NOT :onlySaved OR EXISTS (
                SELECT 1 FROM saved_words s WHERE s.user_id = :user AND s.word_id = w.id))
              AND (:q = '' OR strpos(w.normalized_hangul, :q) > 0
                   OR strpos(lower(coalesce(w.lemma, '')), :q) > 0
                   OR strpos(lower(coalesce(w.romanization, '')), :q) > 0
                   OR (length(:q) >= 2 AND public.similarity(w.normalized_hangul, :q) >= 0.35)
                   OR EXISTS (SELECT 1 FROM word_meanings m WHERE m.word_id = w.id AND m.active
                        AND (strpos(m.normalized_meaning, :q) > 0
                             OR (length(:q) >= 3 AND public.similarity(m.normalized_meaning, :q) >= 0.4))))
            """;
    private static final String SOURCE = """
            FROM words w LEFT JOIN word_favorites f ON f.word_id = w.id AND f.user_id = :user
            """;
    private static final String COLUMNS = """
            w.*, f.word_id IS NOT NULL AS favorite
            """;

    record Word(UUID id, UUID ownerId, UUID authorId, String hangul, String lemma, PartOfSpeech pos, Level level,
                String romanization, String note, String primaryMeaning, Publication status, int version,
                boolean favorite, UUID illustrationMediaId) {
        Summary summary(boolean editable) {
            return new Summary(id, hangul, lemma, pos, level, primaryMeaning, ownerId != null, favorite, status, editable);
        }
    }

    private static final org.springframework.jdbc.core.RowMapper<Word> WORD = (rs, row) -> new Word(
            rs.getObject("id", UUID.class), rs.getObject("owner_id", UUID.class), rs.getObject("author_id", UUID.class),
            rs.getString("hangul"), rs.getString("lemma"), PartOfSpeech.valueOf(rs.getString("pos")),
            Level.valueOf(rs.getString("level")), rs.getString("romanization"), rs.getString("note"),
            rs.getString("primary_meaning"), Publication.valueOf(rs.getString("status")), rs.getInt("version"),
            rs.getBoolean("favorite"), rs.getObject("illustration_media_id", UUID.class));

    private final JdbcClient jdbc;

    VocabularyRepository(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    Page<Word> list(UUID actor, boolean staff, String q, String level, String pos, UUID category,
                    boolean favorites, boolean saved, int page, int size) {
        long offset = Page.offset(page, size);
        String condition = staff ? "w.owner_id IS NULL"
                : "(w.owner_id IS NULL OR w.owner_id = :user) AND w.status = 'PUBLISHED'";
        String where = SOURCE + MATCH.formatted(condition);
        var items = filters(jdbc.sql("SELECT " + COLUMNS + where + """
                ORDER BY CASE WHEN w.normalized_hangul = :q THEN 0
                              WHEN strpos(w.normalized_hangul, :q) = 1 THEN 1
                              WHEN EXISTS (SELECT 1 FROM word_meanings m WHERE m.word_id = w.id AND m.active
                                                AND strpos(m.normalized_meaning, :q) > 0) THEN 2
                              ELSE 3 END,
                  w.normalized_hangul, w.id LIMIT :size OFFSET :offset
                """), actor, q, level, pos, category, favorites, saved)
                .param("size", size).param("offset", offset).query(WORD).list();
        long total = filters(jdbc.sql("SELECT count(*) " + where), actor, q, level, pos, category, favorites, saved)
                .query(Long.class).single();
        return new Page<>(items, page, size, total);
    }

    private JdbcClient.StatementSpec filters(JdbcClient.StatementSpec spec, UUID user, String q, String level,
                                            String pos, UUID category, boolean favorites, boolean saved) {
        return spec.param("user", user).param("q", q).param("level", level).param("pos", pos)
                .param("category", category).param("onlyFavorites", favorites).param("onlySaved", saved);
    }

    void rememberSavedWord(UUID user, UUID word) {
        jdbc.sql("INSERT INTO saved_words (user_id, word_id) VALUES (:user, :word) ON CONFLICT DO NOTHING")
                .param("user", user).param("word", word).update();
    }

    Optional<Word> find(UUID id, UUID user, boolean lock) {
        return jdbc.sql("SELECT " + COLUMNS + SOURCE + "WHERE w.id = :id" + (lock ? " FOR UPDATE OF w" : ""))
                .param("id", id).param("user", user).query(WORD).optional();
    }

    Optional<VocabularyService.WordLink> exactMeaning(UUID user, String term, String meaning,
                                                      boolean needsRomanization) {
        return jdbc.sql("""
                SELECT w.id,m.id FROM words w JOIN word_meanings m ON m.word_id=w.id AND m.active
                WHERE (w.owner_id=:user OR (w.owner_id IS NULL AND
                       (NOT :needs_romanization OR nullif(btrim(w.romanization),'') IS NOT NULL)))
                    AND w.status='PUBLISHED'
                    AND w.normalized_hangul=:term AND m.normalized_meaning=:meaning
                ORDER BY w.owner_id NULLS FIRST,w.id LIMIT 1 FOR SHARE OF w,m
                """).param("user",user).param("term",term).param("meaning",meaning)
                .param("needs_romanization", needsRomanization)
                .query((rs,n) -> new VocabularyService.WordLink(rs.getObject(1,UUID.class),rs.getObject(2,UUID.class))).optional();
    }

    Optional<UUID> insertSuggestion(UUID user, Write input, String normal, String meaning) {
        return attributes(jdbc.sql("""
                INSERT INTO words(owner_id,author_id,hangul,normalized_hangul,lemma,pos,level,romanization,note,
                                  primary_meaning,status,source)
                VALUES (:owner,:owner,:hangul,:normalized,:lemma,:pos,:level,:romanization,:note,:primary,'PUBLISHED','LEARNER')
                ON CONFLICT (owner_id,normalized_hangul,primary_meaning)
                    WHERE owner_id IS NOT NULL AND status<>'ARCHIVED' DO NOTHING
                RETURNING id
                """),input,input.hangul(),normal,meaning).param("owner",user).query(UUID.class).optional();
    }

    UUID insert(UUID owner, UUID author, Write input, String hangul, String normalized, String primary, boolean staff) {
        return attributes(jdbc.sql("""
                INSERT INTO words(owner_id,author_id,hangul,normalized_hangul,lemma,pos,level,romanization,note,
                                  primary_meaning,status,source)
                VALUES (:owner,:author,:hangul,:normalized,:lemma,:pos,:level,:romanization,:note,:primary,:status,:source)
                RETURNING id
                """), input, hangul, normalized, primary)
                .param("owner", owner).param("author", author).param("status", staff ? "DRAFT" : "PUBLISHED")
                .param("source", staff ? "EDITOR" : "LEARNER").query(UUID.class).single();
    }

    void update(UUID id, Write input, String hangul, String normalized, String primary) {
        attributes(jdbc.sql("""
                UPDATE words SET hangul = :hangul, normalized_hangul = :normalized, lemma = :lemma,
                  pos = :pos, level = :level, romanization = :romanization, note = :note,
                  primary_meaning = :primary, version = version + 1, updated_at = now()
                WHERE id = :id
                """), input, hangul, normalized, primary).param("id", id).update();
    }

    private JdbcClient.StatementSpec attributes(JdbcClient.StatementSpec spec, Write input, String hangul, String normalized, String primary) {
        return spec.param("hangul", hangul).param("normalized", normalized)
                .param("lemma", VocabularyService.optionalText(input.lemma()))
                .param("pos", input.pos().name()).param("level", input.level().name())
                .param("romanization", VocabularyService.optionalText(input.romanization()))
                .param("note", VocabularyService.optionalText(input.note())).param("primary", primary);
    }

    void updateStatus(UUID id, Publication status) {
        jdbc.sql("UPDATE words SET status = :status, version = version+1, updated_at = now() WHERE id = :id")
                .param("id", id).param("status", status.name()).update();
    }

    void fillRomanization(UUID owner, UUID word, String romanization) {
        if (romanization == null || romanization.isBlank()) return;
        jdbc.sql("""
                UPDATE words SET romanization = :romanization, version = version + 1, updated_at = now()
                WHERE id = :word AND owner_id = :owner AND status = 'PUBLISHED'
                  AND (romanization IS NULL OR btrim(romanization) = '')
                """).param("word", word).param("owner", owner).param("romanization", romanization).update();
    }

    void replaceMeanings(UUID id, List<String> meanings) {
        jdbc.sql("UPDATE word_meanings SET active = false WHERE word_id = :id").param("id", id).update();
        for (int i = 0; i < meanings.size(); i++) {
            String meaning = meanings.get(i);
            jdbc.sql("""
                    INSERT INTO word_meanings(word_id, meaning_vi, normalized_meaning, sort_order)
                    VALUES (:id,:meaning,:normalized,:idx)
                    ON CONFLICT (word_id,normalized_meaning) DO UPDATE
                      SET meaning_vi = excluded.meaning_vi, sort_order = excluded.sort_order, active = true
                    """).param("id", id).param("meaning", meaning).param("idx", i)
                    .param("normalized", VocabularyService.normalized(meaning)).update();
        }
    }

    void replaceExamples(UUID id, List<Example> examples) {
        jdbc.sql("DELETE FROM word_examples WHERE word_id = :id").param("id", id).update();
        for (int i = 0; i < examples.size(); i++) {
            Example example = examples.get(i);
            jdbc.sql("""
                    INSERT INTO word_examples(word_id, sentence_ko, translation_vi, sort_order, highlight_start, highlight_end)
                    VALUES (:id, :ko, :vi, :idx, :start, :end)
                    """).param("id", id).param("ko", VocabularyService.optionalText(example.sentenceKo()))
                    .param("vi", VocabularyService.optionalText(example.translationVi())).param("idx", i)
                    .param("start", example.highlightStart()).param("end", example.highlightEnd()).update();
        }
    }

    void replaceCategories(UUID id, List<UUID> categories) {
        jdbc.sql("DELETE FROM word_categories WHERE word_id = :id").param("id", id).update();
        for (var category : categories.stream().distinct().toList()) {
            jdbc.sql("INSERT INTO word_categories(word_id,category_id) VALUES (:id,:category)")
                    .param("id", id).param("category", category).update();
        }
    }

    List<Meaning> meanings(UUID id) {
        return jdbc.sql("SELECT id,meaning_vi FROM word_meanings WHERE word_id = :id AND active ORDER BY sort_order,id")
                .param("id", id).query((rs, n) -> new Meaning(rs.getObject(1, UUID.class), rs.getString(2))).list();
    }

    List<Example> examples(UUID id) {
        return jdbc.sql("""
                SELECT sentence_ko,translation_vi,highlight_start,highlight_end
                FROM word_examples WHERE word_id=:id ORDER BY sort_order,id
                """).param("id", id).query((rs, n) -> new Example(rs.getString(1), rs.getString(2),
                rs.getObject(3, Integer.class), rs.getObject(4, Integer.class))).list();
    }

    void updateIllustration(UUID wordId, UUID mediaId) {
        jdbc.sql("""
                UPDATE words SET illustration_media_id=:media, version=version+1, updated_at=now() WHERE id=:word
                """).param("word", wordId).param("media", mediaId).update();
    }

    List<UUID> categoriesFor(UUID id) {
        return jdbc.sql("SELECT category_id FROM word_categories WHERE word_id = :id ORDER BY category_id")
                .param("id", id).query(UUID.class).list();
    }

    List<Category> categories() {
        return jdbc.sql("SELECT id,slug,name FROM categories ORDER BY name,id")
                .query((rs, n) -> new Category(rs.getObject(1, UUID.class), rs.getString(2), rs.getString(3))).list();
    }

    Category addCategory(String slug, String name) {
        UUID id = jdbc.sql("INSERT INTO categories(slug,name) VALUES (:slug,:name) RETURNING id")
                .param("slug", slug).param("name", name).query(UUID.class).single();
        return new Category(id, slug, name);
    }

    boolean categoryExists(UUID id) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM categories WHERE id = :id)").param("id", id)
                .query(Boolean.class).single();
    }

    void favorite(UUID user, UUID id, boolean favorite) {
        String sql = favorite ? "INSERT INTO word_favorites(user_id,word_id) VALUES (:user,:id) ON CONFLICT DO NOTHING"
                : "DELETE FROM word_favorites WHERE user_id = :user AND word_id = :id";
        jdbc.sql(sql).param("user", user).param("id", id).update();
    }
}
