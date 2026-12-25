package com.koreanlearning.media;

import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class MediaRepository {

    private static final RowMapper<MediaAsset> ROW = (rs, row) -> new MediaAsset(
            rs.getObject("id", UUID.class), rs.getObject("owner_id", UUID.class), rs.getString("public_id"),
            rs.getString("format"), rs.getLong("size_bytes"), MediaAsset.Purpose.valueOf(rs.getString("purpose")),
            rs.getString("provider"), MediaAsset.Status.valueOf(rs.getString("status")));

    private final JdbcClient jdbc;

    MediaRepository(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    void insert(MediaAsset asset) {
        jdbc.sql("""
                INSERT INTO media_assets (id, owner_id, public_id, format, size_bytes, purpose, provider, status)
                VALUES (:id, :owner, :publicId, :format, :size, :purpose, :provider, 'PENDING')
                """).param("id", asset.id()).param("owner", asset.ownerId()).param("publicId", asset.publicId())
                .param("format", asset.format()).param("size", asset.sizeBytes()).param("purpose", asset.purpose().name())
                .param("provider", asset.provider()).update();
    }

    MediaAsset activate(UUID id, MediaStorage.Upload uploaded) {
        return jdbc.sql("""
                UPDATE media_assets SET asset_id = :assetId, format = :format, size_bytes = :size, status = 'ACTIVE'
                WHERE id = :id AND status = 'PENDING' RETURNING *
                """).param("id", id).param("assetId", uploaded.assetId()).param("format", uploaded.format())
                .param("size", uploaded.size()).query(ROW).single();
    }

    Optional<MediaAsset> findOwned(UUID id, UUID ownerId, boolean lock) {
        String lockClause = lock ? " FOR UPDATE" : "";
        return jdbc.sql("SELECT * FROM media_assets WHERE id = :id AND owner_id = :owner" + lockClause)
                .param("id", id).param("owner", ownerId).query(ROW).optional();
    }

    Optional<MediaAsset> findDeckCover(UUID id) {
        return jdbc.sql("SELECT * FROM media_assets WHERE id = :id AND purpose = 'DECK_COVER'")
                .param("id", id).query(ROW).optional();
    }

    boolean isDeckCoverInUse(UUID id) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM decks WHERE cover_media_id = :id)")
                .param("id", id).query(Boolean.class).single();
    }

    Optional<MediaAsset> findWordIllustration(UUID id) {
        return jdbc.sql("SELECT * FROM media_assets WHERE id=:id AND purpose='WORD_ILLUSTRATION'")
                .param("id", id).query(ROW).optional();
    }

    boolean isWordIllustrationInUse(UUID id) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM words WHERE illustration_media_id=:id)")
                .param("id", id).query(Boolean.class).single();
    }

    void status(UUID id, MediaAsset.Status status) {
        jdbc.sql("UPDATE media_assets SET status = :status WHERE id = :id")
                .param("id", id).param("status", status.name()).update();
    }
}
