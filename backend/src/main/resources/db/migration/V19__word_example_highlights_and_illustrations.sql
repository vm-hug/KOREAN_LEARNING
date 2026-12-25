ALTER TABLE word_examples
    ADD COLUMN highlight_start integer,
    ADD COLUMN highlight_end integer,
    ADD CONSTRAINT word_examples_highlight_range CHECK (
        (highlight_start IS NULL AND highlight_end IS NULL) OR
        (highlight_start IS NOT NULL AND highlight_end IS NOT NULL
            AND highlight_start >= 0 AND highlight_end > highlight_start)
    );

ALTER TABLE media_assets DROP CONSTRAINT media_assets_purpose_check;
ALTER TABLE media_assets ADD CONSTRAINT media_assets_purpose_check
    CHECK (purpose IN ('AVATAR', 'DECK_COVER', 'WORD_ILLUSTRATION'));

ALTER TABLE words ADD COLUMN illustration_media_id uuid REFERENCES media_assets(id);
CREATE INDEX words_illustration_media_idx ON words(illustration_media_id)
    WHERE illustration_media_id IS NOT NULL;
