package com.koreanlearning.review;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

@Service
public class WeeklyReviewPool {
    public record Entry(String korean, String vietnamese, long weakReviews, long reviews, UUID paidDeck) {}
    public record Learner(UUID id, String timezone) {}
    private final JdbcClient jdbc;

    WeeklyReviewPool(JdbcClient jdbc) { this.jdbc = jdbc; }

    public List<Entry> learned(UUID learner, Instant from, Instant to) {
        return jdbc.sql("""
                WITH learned AS (
                    SELECT r.card_id,count(*) AS reviews,count(*) FILTER (WHERE r.rating IN ('AGAIN','HARD')) AS weak
                    FROM review_logs r
                    WHERE r.user_id=:user AND r.reviewed_at>=:from AND r.reviewed_at<:to
                    GROUP BY r.card_id
                ),
                eligible AS (
                    SELECT DISTINCT ON (c.card_id) c.card_id,
                        CASE c.direction WHEN 'KO_VI' THEN c.front ELSE c.back END AS korean,
                        CASE c.direction WHEN 'KO_VI' THEN c.back ELSE c.front END AS vietnamese,l.weak,l.reviews,
                        p.deck_id AS paid_deck
                    FROM learned l JOIN study_deck_cards c ON c.card_id=l.card_id
                    LEFT JOIN study_paid_decks p ON p.user_id=:user AND p.deck_id=c.deck_id
                    WHERE EXISTS (SELECT 1 FROM study_library_decks d WHERE d.user_id=:user AND d.deck_id=c.deck_id)
                       OR EXISTS (SELECT 1 FROM study_public_decks d WHERE d.deck_id=c.deck_id)
                    ORDER BY c.card_id,(p.deck_id IS NOT NULL),c.deck_id
                )
                SELECT korean,vietnamese,sum(weak) AS weak,sum(reviews) AS reviews,
                       CASE WHEN bool_or(paid_deck IS NULL) THEN NULL ELSE min(paid_deck::text)::uuid END AS paid_deck
                FROM eligible GROUP BY korean,vietnamese ORDER BY sum(weak) DESC,sum(reviews) DESC,korean,vietnamese LIMIT 120
                """).param("user",learner).param("from",OffsetDateTime.ofInstant(from,ZoneOffset.UTC))
                .param("to",OffsetDateTime.ofInstant(to,ZoneOffset.UTC))
                .query((rs,n) -> new Entry(rs.getString("korean"),rs.getString("vietnamese"),rs.getLong("weak"),rs.getLong("reviews"),rs.getObject("paid_deck",UUID.class))).list();
    }

    public List<Learner> recentLearners(Instant recentSince) {
        return jdbc.sql("""
                SELECT u.id,s.timezone FROM users u JOIN user_settings s ON s.user_id=u.id
                WHERE u.status='ACTIVE'
                    AND EXISTS (SELECT 1 FROM review_logs r WHERE r.user_id=u.id AND r.reviewed_at>=:since)
                ORDER BY u.id
                """).param("since",OffsetDateTime.ofInstant(recentSince,ZoneOffset.UTC))
                .query((rs,n) -> new Learner(rs.getObject("id",UUID.class),rs.getString("timezone"))).list();
    }
}
