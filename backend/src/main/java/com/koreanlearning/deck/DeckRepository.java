package com.koreanlearning.deck;

import static com.koreanlearning.deck.DeckDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.common.Publication;
import com.koreanlearning.user.UserAccount.Level;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class DeckRepository {

    private static final String SOURCE = """
            FROM decks d LEFT JOIN user_decks s ON s.deck_id=d.id AND s.user_id=:user
            LEFT JOIN deck_sale_offers offer ON offer.deck_id=d.id
            """;
    private static final String COLUMNS = """
            d.*, s.user_id IS NOT NULL AS saved, coalesce(s.favorite,false) AS favorite,
            offer.product_id,offer.price_minor,offer.currency,
            EXISTS (SELECT 1 FROM study_paid_decks pd WHERE pd.user_id=:user AND pd.deck_id=d.id) AS purchased,
            (SELECT count(*) FROM deck_cards dc WHERE dc.deck_id=d.id) AS card_count
            """;

    record Deck(UUID id, UUID owner, UUID author, String title, String description, Level level, UUID categoryId,
                UUID cover, Visibility visibility, Publication stage, Access access, int version, int cardCount,
                boolean allowCopy, boolean saved, boolean favorite, boolean purchased, Offer offer) {}
    record CardContent(UUID owner, UUID word, UUID meaning, Direction direction, String front, String back,
                       String exampleKo, String exampleVi) {}
    enum Scope {
        LIBRARY("(d.owner_id=:user OR (d.owner_id IS NULL AND (s.user_id IS NOT NULL OR EXISTS (SELECT 1 FROM study_paid_decks pd WHERE pd.user_id=:user AND pd.deck_id=d.id)))) AND d.publication_status='PUBLISHED'"),
        CATALOG("d.visibility='PUBLISHED_CATALOG' AND d.publication_status='PUBLISHED'"),
        STAFF("d.owner_id IS NULL");

        final String condition;
        Scope(String condition) { this.condition = condition; }
    }

    private static final RowMapper<Deck> DECK = (rs, i) -> new Deck(
            rs.getObject("id", UUID.class), rs.getObject("owner_id", UUID.class), rs.getObject("author_id", UUID.class),
            rs.getString("title"), rs.getString("description"), Level.valueOf(rs.getString("level")),
            rs.getObject("category_id", UUID.class), rs.getObject("cover_media_id", UUID.class),
            Visibility.valueOf(rs.getString("visibility")), Publication.valueOf(rs.getString("publication_status")),
            Access.valueOf(rs.getString("access_type")), rs.getInt("version"), rs.getInt("card_count"),
            rs.getBoolean("allow_copy"), rs.getBoolean("saved"), rs.getBoolean("favorite"), rs.getBoolean("purchased"),
            rs.getObject("product_id",UUID.class)==null ? null :
                    new Offer(rs.getObject("product_id",UUID.class),rs.getLong("price_minor"),rs.getString("currency")));

    private final JdbcClient jdbc;

    DeckRepository(JdbcClient jdbc) { this.jdbc = jdbc; }

    Page<Deck> list(UUID user, Scope scope, String q, UUID category, int page, int size) {
        long offset = Page.offset(page, size);
        String where = SOURCE + " WHERE " + scope.condition + """
                 AND (:q='' OR strpos(lower(d.title), :q)>0)
                 AND (cast(:category AS uuid) IS NULL OR d.category_id=:category)
                """;
        var items = jdbc.sql("SELECT " + COLUMNS + where + " ORDER BY d.updated_at DESC,d.id LIMIT :size OFFSET :offset")
                .param("user",user).param("q",q).param("category",category).param("size",size).param("offset",offset)
                .query(DECK).list();
        long count = jdbc.sql("SELECT count(*) " + where).param("user",user).param("q",q).param("category",category)
                .query(Long.class).single();
        return new Page<>(items,page,size,count);
    }

    Optional<Deck> find(UUID id, UUID user, boolean lock) {
        return jdbc.sql("SELECT " + COLUMNS + SOURCE + "WHERE d.id=:id" + (lock ? " FOR UPDATE OF d" : ""))
                .param("id",id).param("user",user).query(DECK).optional();
    }

    void cardsChanged(UUID deck) {
        jdbc.sql("UPDATE decks SET version=version+1,updated_at=now() WHERE id=:id")
                .param("id",deck).update();
    }

    Optional<java.time.Instant> paidOfflineExpiry(UUID user, UUID deck, java.time.Instant cutoff) {
        return jdbc.sql("""
                SELECT CASE WHEN bool_or(e.expires_at IS NULL) THEN :cutoff
                       ELSE least(max(e.expires_at),:cutoff) END AS expires_at
                FROM entitlements e JOIN products p ON p.id=e.product_id
                WHERE e.user_id=:user AND p.deck_id=:deck AND e.status='ACTIVE'
                  AND e.starts_at<=now() AND (e.expires_at IS NULL OR e.expires_at>now())
                HAVING count(*)>0
                """).param("user",user).param("deck",deck)
                .param("cutoff",cutoff.atOffset(java.time.ZoneOffset.UTC))
                .query((rs,n) -> rs.getObject("expires_at",java.time.OffsetDateTime.class).toInstant()).optional();
    }

    UUID insert(UUID owner, UUID author, Write input, Access access, Visibility visibility, boolean allowCopy) {
        return fields(jdbc.sql("""
                INSERT INTO decks(owner_id,author_id,title,description,level,category_id,cover_media_id,
                                  visibility,publication_status,access_type,allow_copy)
                VALUES (:owner,:author,:title,:description,:level,:category,:cover,:visibility,:stage,:access,:allowCopy)
                RETURNING id
                """),input,access).param("owner",owner).param("author",author)
                .param("visibility", visibility.name()).param("allowCopy", allowCopy)
                .param("stage", owner == null ? "DRAFT" : "PUBLISHED").query(UUID.class).single();
    }

    void update(UUID id, Write input, Access access, Visibility visibility, boolean allowCopy) {
        fields(jdbc.sql("""
                UPDATE decks SET title=:title,description=:description,level=:level,category_id=:category,
                    cover_media_id=:cover,access_type=:access,visibility=:visibility,allow_copy=:allowCopy,
                    version=version+1,updated_at=now() WHERE id=:id
                """),input,access).param("id",id).param("visibility",visibility.name())
                .param("allowCopy",allowCopy).update();
    }

    void copyCards(UUID source, UUID target, UUID user) {
        jdbc.sql("""
                WITH originals AS MATERIALIZED (
                    SELECT c.*, dc.sort_order,
                           CASE WHEN c.owner_id IS NULL AND c.meaning_id IS NOT NULL
                                THEN c.id ELSE gen_random_uuid() END AS copy_id
                    FROM deck_cards dc JOIN cards c ON c.id=dc.card_id WHERE dc.deck_id=:source
                ), cloned AS (
                    INSERT INTO cards(id,owner_id,direction,front,back,example_ko,example_vi)
                    SELECT copy_id,:user,direction,front,back,example_ko,example_vi FROM originals WHERE copy_id<>id
                    RETURNING id
                )
                INSERT INTO deck_cards(deck_id,card_id,sort_order)
                SELECT :target,copy_id,sort_order FROM originals
                WHERE copy_id=id OR copy_id IN (SELECT id FROM cloned)
                """).param("source",source).param("target",target).param("user",user).update();
    }

    private JdbcClient.StatementSpec fields(JdbcClient.StatementSpec query, Write input, Access access) {
        return query.param("title",input.title().strip())
                .param("description",input.description()==null ? null : input.description().strip())
                .param("level",input.level().name()).param("category",input.categoryId()).param("cover",input.coverMediaId())
                .param("access",access.name());
    }

    void stage(UUID id, Publication to) {
        jdbc.sql("UPDATE decks SET publication_status=:to,version=version+1,updated_at=now() WHERE id=:id")
                .param("id",id).param("to",to.name()).update();
    }

    List<Card> cards(UUID deck, boolean preview) {
        return jdbc.sql("""
                SELECT c.id,c.word_id,c.direction,c.front,c.back,c.example_ko,c.example_vi,
                       dc.sort_order,dc.preview
                FROM deck_cards dc JOIN cards c ON c.id=dc.card_id
                WHERE dc.deck_id=:deck AND (NOT :preview OR dc.preview)
                ORDER BY dc.sort_order,c.id LIMIT :limit
                """).param("deck",deck).param("preview",preview).param("limit",preview ? 3 : 300)
                .query((rs,i) -> new Card(rs.getObject(1,UUID.class),rs.getObject(2,UUID.class),
                       Direction.valueOf(rs.getString(3)),rs.getString(4),rs.getString(5),rs.getString(6),rs.getString(7),
                       rs.getInt(8),rs.getBoolean(9))).list();
    }

    UUID card(CardContent card, boolean canonical) {
        String reuse = canonical ? """
                ON CONFLICT (word_id,meaning_id,direction) WHERE owner_id IS NULL AND meaning_id IS NOT NULL
                DO UPDATE SET meaning_id=excluded.meaning_id
                """ : "";
        return jdbc.sql("""
                INSERT INTO cards(owner_id,word_id,meaning_id,direction,front,back,example_ko,example_vi)
                VALUES (:owner,:word,:meaning,:direction,:front,:back,:ko,:vi)
                """ + reuse + " RETURNING id").param("owner",card.owner()).param("word",card.word())
                .param("meaning",card.meaning()).param("direction",card.direction().name()).param("front",card.front())
                .param("back",card.back()).param("ko",card.exampleKo()).param("vi",card.exampleVi()).query(UUID.class).single();
    }

    void add(UUID deck, UUID card, boolean preview) {
        jdbc.sql("""
                INSERT INTO deck_cards(deck_id,card_id,sort_order,preview)
                VALUES (:deck,:card,(SELECT coalesce(max(sort_order),-1)+1 FROM deck_cards WHERE deck_id=:deck),:preview)
                ON CONFLICT DO NOTHING
                """).param("deck",deck).param("card",card).param("preview",preview).update();
    }

    Optional<UUID> wordCard(UUID deck, UUID word, UUID meaning, Direction direction) {
        return jdbc.sql("""
                SELECT c.id FROM deck_cards dc JOIN cards c ON c.id=dc.card_id
                WHERE dc.deck_id=:deck AND c.word_id=:word AND c.meaning_id=:meaning AND c.direction=:direction
                ORDER BY dc.sort_order,c.id LIMIT 1
                """).param("deck",deck).param("word",word).param("meaning",meaning)
                .param("direction",direction.name()).query(UUID.class).optional();
    }

    void setPosition(UUID deck, UUID card, int position, Boolean preview) {
        jdbc.sql("""
                UPDATE deck_cards SET sort_order=:position,preview=coalesce(:preview,preview)
                WHERE deck_id=:deck AND card_id=:card
                """).param("deck",deck).param("card",card).param("position",position).param("preview",preview).update();
    }

    void remove(UUID deck, UUID card) {
        jdbc.sql("DELETE FROM deck_cards WHERE deck_id=:deck AND card_id=:card")
                .param("deck",deck).param("card",card).update();
    }

    void save(UUID user, UUID deck, Boolean favorite) {
        jdbc.sql("""
                INSERT INTO user_decks(user_id,deck_id,favorite) VALUES (:user,:deck,coalesce(:favorite,false))
                ON CONFLICT (user_id,deck_id) DO UPDATE SET favorite=coalesce(:favorite,user_decks.favorite)
                """).param("user",user).param("deck",deck).param("favorite",favorite).update();
    }

    void unsave(UUID user, UUID deck) {
        jdbc.sql("DELETE FROM user_decks WHERE user_id=:user AND deck_id=:deck").param("user",user).param("deck",deck).update();
    }
}
