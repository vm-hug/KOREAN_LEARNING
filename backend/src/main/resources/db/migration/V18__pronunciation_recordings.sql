CREATE TABLE pronunciation_recordings (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    lesson_code varchar(32) NOT NULL,
    duration_ms integer NOT NULL CHECK (duration_ms BETWEEN 300 AND 30000),
    audio bytea NOT NULL CHECK (octet_length(audio) BETWEEN 44 AND 1000000),
    created_at timestamptz NOT NULL,
    expires_at timestamptz NOT NULL CHECK (expires_at > created_at)
);
CREATE INDEX pronunciation_recording_owner_idx ON pronunciation_recordings(user_id,created_at DESC,id);
CREATE INDEX pronunciation_recording_expiry_idx ON pronunciation_recordings(expires_at);

CREATE TABLE pronunciation_analyses (
    recording_id uuid REFERENCES pronunciation_recordings(id) ON DELETE CASCADE,
    mode varchar(13) CHECK (mode IN ('TRANSCRIPT','PRONUNCIATION')),
    claim_id uuid NOT NULL,
    started_at timestamptz NOT NULL,
    result jsonb CHECK (jsonb_typeof(result) = 'object'),
    PRIMARY KEY (recording_id,mode)
);

CREATE TABLE pronunciation_calls (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    requested_at timestamptz NOT NULL
);
CREATE INDEX pronunciation_calls_owner_idx ON pronunciation_calls(user_id,requested_at);
CREATE INDEX pronunciation_calls_time_idx ON pronunciation_calls(requested_at);
