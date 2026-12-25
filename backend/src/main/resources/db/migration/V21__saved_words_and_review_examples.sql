CREATE TABLE saved_words (
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    word_id uuid NOT NULL REFERENCES words(id) ON DELETE CASCADE,
    saved_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, word_id)
);

INSERT INTO saved_words (user_id, word_id, saved_at)
SELECT i.owner_id, w.id, min(i.created_at)
FROM learning_imports i
CROSS JOIN LATERAL jsonb_array_elements(i.result -> 'words') AS saved(word)
JOIN words w ON w.id = (saved.word ->> 'wordId')::uuid
    AND (w.owner_id IS NULL OR w.owner_id = i.owner_id)
GROUP BY i.owner_id, w.id;

CREATE OR REPLACE VIEW study_deck_cards AS
SELECT dc.deck_id, dc.card_id, dc.sort_order, c.direction, c.front, c.back, c.example_ko, c.example_vi,
       CASE WHEN w.hangul = CASE c.direction WHEN 'KO_VI' THEN c.front ELSE c.back END
            THEN w.romanization END AS romanization,
       COALESCE(example.sentence_ko, c.example_ko) AS review_example_ko,
       COALESCE(example.translation_vi, c.example_vi) AS review_example_vi,
       example.highlight_start AS example_highlight_start,
       example.highlight_end AS example_highlight_end
FROM deck_cards dc
JOIN cards c ON c.id = dc.card_id
LEFT JOIN words w ON w.id = c.word_id AND w.status = 'PUBLISHED'
    AND (w.owner_id IS NULL OR w.owner_id = c.owner_id)
LEFT JOIN LATERAL (
    SELECT e.sentence_ko, e.translation_vi, e.highlight_start, e.highlight_end
    FROM word_examples e
    WHERE e.word_id = w.id AND e.highlight_start IS NOT NULL
    ORDER BY (e.sentence_ko IS NOT DISTINCT FROM c.example_ko) DESC, e.sort_order, e.id
    LIMIT 1
) example ON true;
