CREATE TABLE practice_materials (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    kind varchar(5) NOT NULL CHECK (kind IN ('STORY','TOPIK')),
    title varchar(120) NOT NULL,
    level varchar(12) NOT NULL CHECK (level IN ('BEGINNER','INTERMEDIATE','ADVANCED')),
    topic varchar(80) NOT NULL,
    source varchar(300) NOT NULL,
    minutes integer,
    topik_band integer,
    status varchar(12) NOT NULL DEFAULT 'DRAFT' CHECK (status IN ('DRAFT','IN_REVIEW','PUBLISHED','ARCHIVED')),
    version integer NOT NULL DEFAULT 1 CHECK (version > 0),
    author_id uuid REFERENCES users(id) ON DELETE SET NULL,
    paragraphs jsonb NOT NULL CHECK (jsonb_typeof(paragraphs) = 'array'),
    questions jsonb NOT NULL CHECK (jsonb_typeof(questions) = 'array'),
    audio_wav bytea,
    CHECK ((kind='STORY' AND minutes IS NULL AND topik_band IS NULL)
        OR (kind='TOPIK' AND minutes IS NOT NULL AND minutes BETWEEN 1 AND 120
            AND topik_band IS NOT NULL AND topik_band IN (1,2) AND audio_wav IS NULL))
);
CREATE INDEX practice_catalog_idx ON practice_materials(kind,status,title,id);

CREATE TABLE story_progress (
    user_id uuid REFERENCES users(id) ON DELETE CASCADE,
    material_id uuid REFERENCES practice_materials(id) ON DELETE CASCADE,
    material_version integer NOT NULL CHECK (material_version > 0),
    paragraphs_read integer NOT NULL CHECK (paragraphs_read >= 0),
    updated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id,material_id)
);

CREATE TABLE practice_attempts (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    material_id uuid NOT NULL REFERENCES practice_materials(id),
    material_version integer NOT NULL CHECK (material_version > 0),
    title varchar(120) NOT NULL,
    questions jsonb NOT NULL CHECK (jsonb_typeof(questions) = 'array'),
    answers jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(answers) = 'object'),
    started_at timestamptz NOT NULL,
    expires_at timestamptz,
    submitted_at timestamptz,
    CHECK (expires_at IS NULL OR expires_at > started_at),
    CHECK (submitted_at IS NULL OR submitted_at >= started_at)
);
CREATE UNIQUE INDEX practice_attempt_active_idx ON practice_attempts(user_id,material_id) WHERE submitted_at IS NULL;
CREATE INDEX practice_attempt_history_idx ON practice_attempts(user_id,material_id,started_at DESC,id);
