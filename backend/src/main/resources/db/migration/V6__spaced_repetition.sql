CREATE TABLE user_card_progress (
    user_id uuid REFERENCES users(id) ON DELETE CASCADE,
    card_id uuid REFERENCES cards(id),
    state varchar(12) NOT NULL CHECK (state IN ('LEARNING','REVIEW','RELEARNING')),
    due_at timestamptz NOT NULL,
    interval_days integer NOT NULL CHECK (interval_days >= 0),
    ease_factor double precision NOT NULL CHECK (ease_factor >= 1.3),
    repetitions integer NOT NULL CHECK (repetitions >= 0),
    lapses integer NOT NULL CHECK (lapses >= 0),
    last_review_at timestamptz NOT NULL,
    algorithm_version varchar(20) NOT NULL,
    version integer NOT NULL CHECK (version > 0),
    PRIMARY KEY (user_id, card_id)
);
CREATE INDEX user_card_progress_due_idx ON user_card_progress(user_id, due_at);

CREATE TABLE study_sessions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    deck_id uuid REFERENCES decks(id),
    mode varchar(8) NOT NULL CHECK (mode IN ('QUEUE','MISTAKE')),
    started_at timestamptz NOT NULL,
    ended_at timestamptz,
    UNIQUE (id, user_id)
);
CREATE UNIQUE INDEX one_active_study_per_user ON study_sessions(user_id) WHERE ended_at IS NULL;

CREATE TABLE study_session_cards (
    session_id uuid REFERENCES study_sessions(id) ON DELETE CASCADE,
    card_id uuid REFERENCES cards(id),
    sort_order integer NOT NULL,
    progress_version integer NOT NULL,
    PRIMARY KEY (session_id, card_id)
);

CREATE TABLE review_logs (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    event_id uuid NOT NULL UNIQUE,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    card_id uuid NOT NULL REFERENCES cards(id),
    session_id uuid NOT NULL,
    rating varchar(5) NOT NULL CHECK (rating IN ('AGAIN','HARD','GOOD','EASY')),
    previous_due_at timestamptz,
    next_due_at timestamptz NOT NULL,
    reviewed_at timestamptz NOT NULL,
    duration_ms integer NOT NULL CHECK (duration_ms BETWEEN 0 AND 300000),
    algorithm_version varchar(20) NOT NULL,
    previous_version integer NOT NULL,
    next_version integer NOT NULL,
    next_state varchar(12) NOT NULL CHECK (next_state IN ('LEARNING','REVIEW','RELEARNING')),
    next_interval_days integer NOT NULL,
    UNIQUE (session_id, card_id),
    FOREIGN KEY (session_id,user_id) REFERENCES study_sessions(id,user_id) ON DELETE CASCADE,
    FOREIGN KEY (session_id,card_id) REFERENCES study_session_cards(session_id,card_id) ON DELETE CASCADE
);
CREATE INDEX review_logs_user_time_idx ON review_logs(user_id, reviewed_at DESC);
CREATE INDEX review_logs_user_card_idx ON review_logs(user_id, card_id, reviewed_at DESC);
