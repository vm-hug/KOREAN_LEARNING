CREATE TABLE learner_quiz_drafts (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    deck_id uuid NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
    title varchar(100) NOT NULL,
    questions jsonb NOT NULL CHECK (jsonb_typeof(questions) = 'array' AND jsonb_array_length(questions) BETWEEN 1 AND 5),
    created_at timestamptz NOT NULL,
    saved_at timestamptz
);

CREATE INDEX learner_quiz_drafts_saved_idx
    ON learner_quiz_drafts(owner_id, saved_at DESC, id) WHERE saved_at IS NOT NULL;
CREATE INDEX learner_quiz_drafts_expiry_idx ON learner_quiz_drafts(created_at) WHERE saved_at IS NULL;
