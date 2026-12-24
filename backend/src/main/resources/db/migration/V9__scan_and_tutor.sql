CREATE TABLE ai_quota_counters (
    user_id uuid REFERENCES users(id) ON DELETE CASCADE,
    quota_key varchar(12) NOT NULL,
    day date NOT NULL,
    used integer NOT NULL CHECK (used > 0),
    PRIMARY KEY (user_id, quota_key, day)
);

CREATE TABLE ai_usage_logs (
    request_id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    operation varchar(20) NOT NULL,
    provider varchar(20) NOT NULL,
    model varchar(80) NOT NULL,
    input_tokens integer,
    output_tokens integer,
    estimated_cost_usd numeric(12, 6),
    status varchar(12) NOT NULL CHECK (status IN ('RUNNING', 'OK', 'FAILED')),
    error_code varchar(50),
    latency_ms bigint,
    occurred_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ai_usage_user_time_idx ON ai_usage_logs(user_id, occurred_at DESC);
CREATE INDEX ai_usage_time_idx ON ai_usage_logs(occurred_at);

CREATE TABLE scan_documents (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    source varchar(16) NOT NULL CHECK (source IN ('TEXT','IMAGE','DEVICE','DEMO')),
    original_text text NOT NULL DEFAULT '',
    edited_text text NOT NULL DEFAULT '',
    revision integer NOT NULL DEFAULT 1 CHECK (revision > 0),
    status varchar(12) NOT NULL CHECK (status IN ('PROCESSING','READY','FAILED')),
    job_id uuid,
    job_kind varchar(12),
    error_code varchar(50),
    history boolean NOT NULL,
    retention_at timestamptz NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now(),
    CHECK ((status='PROCESSING') = (job_id IS NOT NULL AND job_kind IS NOT NULL))
);
CREATE INDEX scan_documents_owner_idx ON scan_documents(owner_id, updated_at DESC) WHERE history;
CREATE INDEX scan_documents_retention_idx ON scan_documents(retention_at);

CREATE TABLE scan_results (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    document_id uuid NOT NULL REFERENCES scan_documents(id) ON DELETE CASCADE,
    revision integer NOT NULL,
    translation_vi text NOT NULL,
    provider varchar(20) NOT NULL,
    model varchar(80) NOT NULL,
    UNIQUE (document_id, revision)
);

CREATE TABLE scan_candidates (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    result_id uuid NOT NULL REFERENCES scan_results(id) ON DELETE CASCADE,
    surface varchar(100) NOT NULL,
    lemma varchar(100) NOT NULL,
    part_of_speech varchar(20) NOT NULL,
    meaning_vi varchar(240) NOT NULL,
    example_ko varchar(250),
    example_vi varchar(250),
    start_offset integer NOT NULL CHECK (start_offset >= 0),
    end_offset integer NOT NULL CHECK (end_offset > start_offset),
    UNIQUE (result_id, start_offset, end_offset)
);

CREATE TABLE ai_conversations (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title varchar(100) NOT NULL,
    level varchar(16) NOT NULL,
    scenario varchar(20) NOT NULL,
    active_request uuid,
    attempt_id uuid,
    started_at timestamptz,
    retention_at timestamptz NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ai_conversations_owner_idx ON ai_conversations(owner_id, updated_at DESC);
CREATE INDEX ai_conversations_retention_idx ON ai_conversations(retention_at);

CREATE TABLE ai_messages (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id uuid NOT NULL REFERENCES ai_conversations(id) ON DELETE CASCADE,
    request_id uuid NOT NULL,
    role varchar(10) NOT NULL CHECK (role IN ('USER','TUTOR')),
    body text NOT NULL,
    suggestions jsonb,
    provider varchar(20),
    model varchar(80),
    status varchar(12) NOT NULL CHECK (status IN ('PENDING','READY','FAILED')),
    error_code varchar(50),
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (conversation_id, request_id, role)
);
CREATE INDEX ai_messages_conversation_idx ON ai_messages(conversation_id, created_at DESC);

CREATE TABLE learning_imports (
    owner_id uuid REFERENCES users(id) ON DELETE CASCADE,
    source_id uuid NOT NULL,
    request_id uuid NOT NULL,
    input jsonb NOT NULL,
    result jsonb NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (owner_id, source_id, request_id)
);
CREATE INDEX learning_imports_time_idx ON learning_imports(created_at);
