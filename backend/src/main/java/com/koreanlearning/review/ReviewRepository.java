package com.koreanlearning.review;

import static com.koreanlearning.review.ReviewDtos.*;

import com.koreanlearning.learning.HangulRomanization;
import com.koreanlearning.review.ReviewScheduler.Progress;
import com.koreanlearning.review.ReviewScheduler.Rating;
import com.koreanlearning.review.ReviewScheduler.State;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class ReviewRepository {

    // Only the published read views are used here. Explicit deck access is checked by DeckService.
    private static final String CANDIDATES = """
            WITH eligible AS (
                SELECT DISTINCT ON (c.card_id) c.*, p.version, p.state, p.due_at
                FROM study_deck_cards c
                LEFT JOIN user_card_progress p ON p.card_id=c.card_id AND p.user_id=:user
                WHERE (cast(:deck AS uuid) IS NOT NULL AND c.deck_id=:deck)
                   OR (cast(:deck AS uuid) IS NULL AND (
                      EXISTS (SELECT 1 FROM study_library_decks d WHERE d.user_id=:user AND d.deck_id=c.deck_id)
                      OR (p.user_id IS NOT NULL AND EXISTS (SELECT 1 FROM study_public_decks d WHERE d.deck_id=c.deck_id))))
                ORDER BY c.card_id,c.sort_order,c.deck_id
            )
            """;

    record SessionRecord(UUID id, UUID deck, String mode, Instant started, Instant ended, int size) {}
    record ReviewEvent(Result result, UUID session, Rating rating, int previousVersion, Instant clientCreatedAt) {}
    record OfflinePack(UUID deck, int version, Instant issued, Instant expires) {}
    record Counts(long due, long fresh) {}

    private static final RowMapper<Card> CARD = (rs,n) -> {
        String direction = rs.getString("direction"), front = rs.getString("front"), back = rs.getString("back");
        String romanization = rs.getString("romanization");
        if (romanization == null || romanization.isBlank()) {
            String korean = direction.equals("KO_VI") ? front : back;
            String reading = HangulRomanization.syllables(korean);
            romanization = reading.equals(korean) ? null : reading;
        }
        return new Card(rs.getObject("card_id",UUID.class),rs.getObject("deck_id",UUID.class),direction,front,back,
                romanization,rs.getString("review_example_ko"),rs.getString("review_example_vi"),
                rs.getObject("example_highlight_start",Integer.class),rs.getObject("example_highlight_end",Integer.class),
                rs.getInt("version"),rs.getString("state")==null ? State.NEW : State.valueOf(rs.getString("state")),instant(rs,"due_at"));
    };

    private static final RowMapper<SessionRecord> SESSION = (rs,n) -> new SessionRecord(
            rs.getObject("id",UUID.class),rs.getObject("deck_id",UUID.class),rs.getString("mode"),
            instant(rs,"started_at"),instant(rs,"ended_at"),rs.getInt("size"));

    private final JdbcClient jdbc;

    ReviewRepository(JdbcClient jdbc) { this.jdbc = jdbc; }

    void lockUser(UUID user) {
        jdbc.sql("SELECT user_id FROM user_settings WHERE user_id=:user FOR UPDATE").param("user",user)
                .query(UUID.class).single();
    }

    Optional<UUID> active(UUID user) {
        return jdbc.sql("SELECT id FROM study_sessions WHERE user_id=:user AND ended_at IS NULL").param("user",user)
                .query(UUID.class).optional();
    }

    private JdbcClient.StatementSpec scope(String sql, UUID user, UUID deck) {
        return jdbc.sql(CANDIDATES + sql).param("user",user).param("deck",deck);
    }

    Counts count(UUID user, UUID deck, Instant now) {
        return scope("""
                SELECT count(*) FILTER (WHERE due_at<=:now),
                       count(*) FILTER (WHERE version IS NULL) FROM eligible
                """,user,deck).param("now",utc(now)).query((rs,n) -> new Counts(rs.getLong(1),rs.getLong(2))).single();
    }

    List<Card> queue(UUID user, UUID deck, Instant now, int newRemaining, int limit, boolean shuffle, String direction) {
        return scope("""
                SELECT * FROM (
                    (SELECT *,0 AS priority,
                        row_number() OVER (ORDER BY CASE WHEN :shuffle THEN random() END,due_at,sort_order,card_id) AS ordinal
                     FROM eligible WHERE due_at<=:now AND (:direction='' OR direction=:direction)
                     ORDER BY ordinal LIMIT :limit)
                    UNION ALL
                    (SELECT *,1 AS priority,
                        row_number() OVER(ORDER BY CASE WHEN :shuffle THEN random() END,sort_order,card_id) AS ordinal
                     FROM eligible WHERE version IS NULL AND (:direction='' OR direction=:direction)
                     ORDER BY ordinal LIMIT :fresh)
                ) queue ORDER BY priority,ordinal LIMIT :limit
                """,user,deck).param("now",utc(now)).param("limit",limit).param("fresh",Math.min(newRemaining,limit))
                .param("shuffle",shuffle).param("direction",direction).query(CARD).list();
    }

    Optional<Card> eligible(UUID user, UUID deck, UUID card) {
        return scope("SELECT * FROM eligible WHERE card_id=:card",user,deck).param("card",card).query(CARD).optional();
    }

    int newReviewed(UUID user, Instant start, Instant end) {
        return jdbc.sql("""
                SELECT count(*) FROM review_logs WHERE user_id=:user AND previous_version=0
                    AND reviewed_at>=:start AND reviewed_at<:end
                """).param("user",user).param("start",utc(start)).param("end",utc(end)).query(Integer.class).single();
    }

    UUID start(UUID user, UUID deck, String mode, Instant now) {
        return jdbc.sql("""
                INSERT INTO study_sessions(user_id,deck_id,mode,started_at) VALUES (:user,:deck,:mode,:time) RETURNING id
                """).param("user",user).param("deck",deck).param("mode",mode).param("time",utc(now))
                .query(UUID.class).single();
    }

    UUID startOffline(UUID user, UUID deck, Instant now, int version, Instant expires) {
        UUID session=jdbc.sql("""
                INSERT INTO study_sessions(user_id,deck_id,mode,started_at,ended_at)
                VALUES (:user,:deck,'OFFLINE',:time,:time) RETURNING id
                """).param("user",user).param("deck",deck).param("time",utc(now)).query(UUID.class).single();
        jdbc.sql("""
                INSERT INTO offline_review_packs(session_id,deck_version,expires_at)
                VALUES (:id,:version,:expires)
                """).param("id",session).param("version",version).param("expires",utc(expires)).update();
        return session;
    }

    Optional<OfflinePack> offlinePack(UUID user, UUID id) {
        return jdbc.sql("""
                SELECT s.deck_id,s.started_at,p.deck_version,p.expires_at
                FROM offline_review_packs p JOIN study_sessions s ON s.id=p.session_id
                WHERE s.user_id=:user AND p.session_id=:id
                """).param("user",user).param("id",id).query((rs,n) ->
                new OfflinePack(rs.getObject("deck_id",UUID.class),rs.getInt("deck_version"),
                        instant(rs,"started_at"),instant(rs,"expires_at"))).optional();
    }

    Optional<Integer> offlineBaseVersion(UUID pack, UUID card) {
        return jdbc.sql("""
                SELECT progress_version FROM study_session_cards WHERE session_id=:pack AND card_id=:card
                """).param("pack",pack).param("card",card).query(Integer.class).optional();
    }

    void addCards(UUID session, List<Card> cards) {
        for (int position=0; position<cards.size(); position++) {
            Card card = cards.get(position);
            jdbc.sql("""
                    INSERT INTO study_session_cards(session_id,card_id,sort_order,progress_version)
                    VALUES (:session,:card,:position,:version)
                    """).param("session",session).param("card",card.cardId()).param("position",position)
                    .param("version",card.version()).update();
        }
    }

    Optional<SessionRecord> session(UUID user, UUID id) {
        return jdbc.sql("""
                SELECT s.*,(SELECT count(*) FROM study_session_cards c WHERE c.session_id=s.id) AS size
                FROM study_sessions s WHERE s.user_id=:user AND s.id=:id AND s.mode<>'OFFLINE'
                """).param("user",user).param("id",id).query(SESSION).optional();
    }

    List<Card> pending(UUID user, UUID deck, UUID session) {
        return scope("""
                SELECT e.* FROM eligible e JOIN study_session_cards c ON c.card_id=e.card_id
                WHERE c.session_id=:session AND NOT EXISTS (
                    SELECT 1 FROM review_logs l WHERE l.session_id=:session AND l.card_id=e.card_id)
                ORDER BY c.sort_order
                """,user,deck).param("session",session).query(CARD).list();
    }

    boolean contains(UUID session, UUID card) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM study_session_cards WHERE session_id=:session AND card_id=:card)")
                .param("session",session).param("card",card).query(Boolean.class).single();
    }

    Progress progress(UUID user, UUID card) {
        return jdbc.sql("SELECT * FROM user_card_progress WHERE user_id=:user AND card_id=:card")
                .param("user",user).param("card",card).query((rs,n) -> new Progress(State.valueOf(rs.getString("state")),
                        instant(rs,"due_at"),rs.getInt("interval_days"),rs.getDouble("ease_factor"),
                        rs.getInt("repetitions"),rs.getInt("lapses"),rs.getInt("version"))).optional().orElseGet(Progress::fresh);
    }

    void writeProgress(UUID user, UUID card, Progress next, Instant now) {
        jdbc.sql("""
                INSERT INTO user_card_progress(user_id,card_id,state,due_at,interval_days,ease_factor,repetitions,lapses,
                                               last_review_at,algorithm_version,version)
                VALUES (:user,:card,:state,:due,:interval,:ease,:repetitions,:lapses,:now,:algorithm,:version)
                ON CONFLICT (user_id,card_id) DO UPDATE SET state=excluded.state,due_at=excluded.due_at,
                  interval_days=excluded.interval_days,ease_factor=excluded.ease_factor,repetitions=excluded.repetitions,
                  lapses=excluded.lapses,last_review_at=excluded.last_review_at,
                  algorithm_version=excluded.algorithm_version,version=excluded.version
                """).param("user",user).param("card",card).param("state",next.state().name()).param("due",utc(next.due()))
                .param("interval",next.interval()).param("ease",next.ease()).param("repetitions",next.repetitions())
                .param("lapses",next.lapses()).param("now",utc(now)).param("algorithm",ReviewScheduler.VERSION)
                .param("version",next.version()).update();
    }

    Optional<ReviewEvent> existing(UUID user, UUID event) {
        return jdbc.sql("SELECT * FROM review_logs WHERE user_id=:user AND event_id=:event")
                .param("user",user).param("event",event).query((rs,n) -> new ReviewEvent(
                        new Result(event,rs.getObject("card_id",UUID.class),State.valueOf(rs.getString("next_state")),
                                   instant(rs,"next_due_at"),rs.getInt("next_interval_days"),rs.getInt("next_version")),
                        rs.getObject("session_id",UUID.class),Rating.valueOf(rs.getString("rating")),
                        rs.getInt("previous_version"),instant(rs,"client_created_at"))).optional();
    }

    boolean alreadyRated(UUID session, UUID card) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM review_logs WHERE session_id=:session AND card_id=:card)")
                .param("session",session).param("card",card).query(Boolean.class).single();
    }

    Instant lastActivity(UUID session, Instant started) {
        return jdbc.sql("SELECT coalesce(max(reviewed_at), :started) AS last_at FROM review_logs WHERE session_id=:session")
                .param("session",session).param("started",started.atOffset(java.time.ZoneOffset.UTC))
                .query((rs,n) -> instant(rs,"last_at")).single();
    }

    void log(UUID user, RatingInput input, Progress previous, Progress next, Instant now, long duration) {
        log(user,input,previous,next,now,duration,null);
    }

    void log(UUID user, RatingInput input, Progress previous, Progress next, Instant now, long duration,
             Instant clientCreatedAt) {
        jdbc.sql("""
                INSERT INTO review_logs(event_id,user_id,card_id,session_id,rating,previous_due_at,next_due_at,reviewed_at,
                                        duration_ms,algorithm_version,previous_version,next_version,next_state,next_interval_days,client_created_at)
                VALUES (:event,:user,:card,:session,:rating,:previous,:next,:now,:duration,:algorithm,
                        :beforeVersion,:afterVersion,:state,:interval,:clientCreated)
                """).param("event",input.eventId()).param("user",user).param("card",input.cardId())
                .param("session",input.sessionId()).param("rating",input.rating().name()).param("previous",utc(previous.due()))
                .param("next",utc(next.due())).param("now",utc(now)).param("duration",duration)
                .param("algorithm",ReviewScheduler.VERSION).param("beforeVersion",previous.version())
                .param("afterVersion",next.version()).param("state",next.state().name()).param("interval",next.interval())
                .param("clientCreated",utc(clientCreatedAt))
                .update();
    }

    Summary summary(UUID session) {
        return jdbc.sql("""
                SELECT count(*),count(*) FILTER (WHERE rating IN ('GOOD','EASY')),
                    count(*) FILTER (WHERE rating='AGAIN'),coalesce(sum(duration_ms),0)/1000
                FROM review_logs WHERE session_id=:session
                """).param("session",session).query((rs,n) -> new Summary(rs.getLong(1),rs.getLong(2),rs.getLong(3),rs.getLong(4)))
                .single();
    }

    void complete(UUID session, Instant now) {
        jdbc.sql("UPDATE study_sessions SET ended_at=:now WHERE id=:id AND ended_at IS NULL")
                .param("id",session).param("now",utc(now)).update();
    }

    List<Activity> activity(UUID user, String timezone, Instant from, Instant to) {
        return jdbc.sql("""
                SELECT cast(reviewed_at AT TIME ZONE :tz AS date) AS day, count(*),
                    count(*) FILTER (WHERE rating IN ('GOOD','EASY')),count(*) FILTER (WHERE rating='AGAIN'),
                    coalesce(sum(duration_ms),0)/1000,count(DISTINCT session_id)
                FROM review_logs WHERE user_id=:user AND reviewed_at>=:from AND reviewed_at<:to
                GROUP BY day ORDER BY day
                """).param("user",user).param("tz",timezone).param("from",utc(from)).param("to",utc(to))
                .query((rs,n) -> new Activity(rs.getObject(1,LocalDate.class),rs.getLong(2),rs.getLong(3),rs.getLong(4),
                                              rs.getLong(5),rs.getLong(6))).list();
    }

    List<LocalDate> studiedDays(UUID user, String tz) {
        return jdbc.sql("""
                SELECT DISTINCT cast(reviewed_at AT TIME ZONE :tz AS date) AS day
                FROM review_logs WHERE user_id=:user ORDER BY day DESC
                """).param("tz",tz).param("user",user).query(LocalDate.class).list();
    }

    long mastered(UUID user) {
        return scope("""
                SELECT count(*) FROM eligible e JOIN user_card_progress p ON p.user_id=:user AND p.card_id=e.card_id
                WHERE p.state='REVIEW' AND p.interval_days>=21
                """,user,null).query(Long.class).single();
    }

    List<Mistake> mistakes(UUID user, int limit, long offset) {
        return scope("""
                , forgotten AS (
                  SELECT card_id, count(*) AS times, max(reviewed_at) AS latest
                  FROM review_logs WHERE user_id=:user AND rating='AGAIN' GROUP BY card_id
                )
                SELECT e.card_id,e.front,e.back,e.direction,f.times,f.latest,
                  (SELECT count(*)>=2 FROM review_logs r
                   WHERE r.user_id=:user AND r.card_id=e.card_id AND r.rating IN ('GOOD','EASY')
                     AND r.reviewed_at > f.latest) AS improved
                FROM eligible e JOIN forgotten f ON f.card_id=e.card_id
                ORDER BY f.latest DESC,e.card_id LIMIT :size OFFSET :offset
                """,user,null).param("size",limit).param("offset",offset).query((rs,n) -> new Mistake(
                        rs.getObject(1,UUID.class),rs.getString(2),rs.getString(3),rs.getString(4),
                        rs.getLong(5),instant(rs,"latest"),rs.getBoolean("improved"))).list();
    }

    long mistakeCount(UUID user) {
        return scope("""
                SELECT count(*) FROM eligible e WHERE EXISTS (
                    SELECT 1 FROM review_logs l WHERE l.user_id=:user AND l.card_id=e.card_id AND l.rating='AGAIN')
                """,user,null).query(Long.class).single();
    }

    boolean wasForgotten(UUID user, UUID card) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM review_logs WHERE user_id=:user AND card_id=:card AND rating='AGAIN')")
                .param("user",user).param("card",card).query(Boolean.class).single();
    }

    private static OffsetDateTime utc(Instant value) {
        return value == null ? null : value.atOffset(ZoneOffset.UTC);
    }

    private static Instant instant(java.sql.ResultSet rs, String column) throws java.sql.SQLException {
        var value = rs.getObject(column, OffsetDateTime.class);
        return value == null ? null : value.toInstant();
    }
}
