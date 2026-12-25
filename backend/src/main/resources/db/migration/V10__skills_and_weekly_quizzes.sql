CREATE TABLE grammar_lessons (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    title varchar(120) NOT NULL,
    level varchar(16) NOT NULL CHECK (level IN ('BEGINNER','INTERMEDIATE','ADVANCED')),
    topic varchar(80) NOT NULL,
    explanation_vi varchar(5000) NOT NULL,
    related_words jsonb NOT NULL DEFAULT '[]' CHECK (jsonb_typeof(related_words) = 'array'),
    examples jsonb NOT NULL CHECK (jsonb_typeof(examples) = 'array'),
    author_id uuid REFERENCES users(id),
    status varchar(12) NOT NULL CHECK (status IN ('DRAFT','IN_REVIEW','PUBLISHED','ARCHIVED')),
    version integer NOT NULL DEFAULT 1
);

CREATE TABLE exercises (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    skill varchar(12) NOT NULL CHECK (skill IN ('LISTENING','SENTENCE','GRAMMAR')),
    level varchar(16) NOT NULL CHECK (level IN ('BEGINNER','INTERMEDIATE','ADVANCED')),
    lesson_id uuid REFERENCES grammar_lessons(id),
    prompt varchar(400) NOT NULL,
    explanation varchar(1200) NOT NULL,
    tokens jsonb NOT NULL,
    accepted_orders jsonb NOT NULL,
    accepted_texts jsonb NOT NULL,
    audio_asset varchar(80),
    audio_bytes bytea,
    audio_type varchar(24),
    author_id uuid REFERENCES users(id),
    status varchar(12) NOT NULL CHECK (status IN ('DRAFT','IN_REVIEW','PUBLISHED','ARCHIVED')),
    version integer NOT NULL DEFAULT 1,
    CHECK ((skill = 'GRAMMAR') = (lesson_id IS NOT NULL)),
    CHECK ((audio_bytes IS NULL) = (audio_type IS NULL))
);
CREATE INDEX exercise_catalog_idx ON exercises(skill, status, level, lesson_id);

CREATE TABLE exercise_attempts (
    event_id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    exercise_id uuid NOT NULL REFERENCES exercises(id),
    exercise_version integer NOT NULL,
    answer jsonb NOT NULL,
    feedback jsonb NOT NULL,
    correct boolean NOT NULL,
    submitted_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX exercise_attempt_lookup_idx ON exercise_attempts(user_id, exercise_id, exercise_version, correct);
CREATE INDEX exercise_mistake_owner_idx ON exercise_attempts(user_id, submitted_at DESC) WHERE NOT correct;

CREATE TABLE lesson_progress (
    user_id uuid REFERENCES users(id) ON DELETE CASCADE,
    lesson_id uuid REFERENCES grammar_lessons(id),
    lesson_version integer NOT NULL,
    completed_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, lesson_id)
);

CREATE TABLE writing_attempts (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    deck_id uuid REFERENCES decks(id),
    text_ko varchar(80) NOT NULL,
    character_count integer NOT NULL CHECK (character_count BETWEEN 1 AND 80),
    completed_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX writing_attempt_owner_idx ON writing_attempts(user_id, completed_at DESC);

CREATE TABLE weekly_quizzes (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    week_start date NOT NULL,
    timezone varchar(80) NOT NULL,
    questions jsonb NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (user_id, week_start),
    UNIQUE (id, user_id)
);

CREATE TABLE quiz_attempts (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    quiz_id uuid NOT NULL,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    answers jsonb,
    report jsonb,
    started_at timestamptz NOT NULL DEFAULT now(),
    submitted_at timestamptz,
    FOREIGN KEY (quiz_id, user_id) REFERENCES weekly_quizzes(id, user_id) ON DELETE CASCADE,
    UNIQUE (quiz_id, user_id)
);
CREATE INDEX quiz_attempt_history_idx ON quiz_attempts(user_id, submitted_at DESC);

CREATE TABLE quiz_mistakes (
    attempt_id uuid REFERENCES quiz_attempts(id) ON DELETE CASCADE,
    question_id uuid,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    front varchar(250) NOT NULL,
    expected varchar(250) NOT NULL,
    answer varchar(250) NOT NULL,
    explanation varchar(600) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (attempt_id, question_id)
);
CREATE INDEX quiz_mistakes_owner_idx ON quiz_mistakes(user_id, created_at DESC);
