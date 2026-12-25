ALTER TABLE study_sessions DROP CONSTRAINT study_sessions_mode_check;
ALTER TABLE study_sessions ADD CONSTRAINT study_sessions_mode_check CHECK (mode IN ('QUEUE','MISTAKE','OFFLINE'));

CREATE TABLE offline_review_packs (
    session_id uuid PRIMARY KEY REFERENCES study_sessions(id) ON DELETE CASCADE,
    deck_version integer NOT NULL CHECK (deck_version > 0),
    expires_at timestamptz NOT NULL
);

ALTER TABLE review_logs ADD COLUMN client_created_at timestamptz;
