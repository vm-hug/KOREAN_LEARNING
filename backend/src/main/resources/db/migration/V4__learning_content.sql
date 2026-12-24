CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA public;

CREATE TABLE categories (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    slug varchar(60) NOT NULL UNIQUE,
    name varchar(80) NOT NULL
);

CREATE TABLE words (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id uuid REFERENCES users(id),
    author_id uuid REFERENCES users(id),
    hangul varchar(100) NOT NULL,
    normalized_hangul varchar(100) NOT NULL,
    lemma varchar(100),
    pos varchar(20) NOT NULL,
    level varchar(16) NOT NULL CHECK (level IN ('BEGINNER','INTERMEDIATE','ADVANCED')),
    romanization varchar(100),
    note varchar(600),
    primary_meaning varchar(240) NOT NULL,
    status varchar(12) NOT NULL CHECK (status IN ('DRAFT','IN_REVIEW','PUBLISHED','ARCHIVED')),
    source varchar(16) NOT NULL CHECK (source IN ('SEED','EDITOR','LEARNER')),
    version integer NOT NULL DEFAULT 1,
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX words_shared_unique ON words(normalized_hangul, primary_meaning)
    WHERE owner_id IS NULL AND status <> 'ARCHIVED';
CREATE UNIQUE INDEX words_personal_unique ON words(owner_id, normalized_hangul, primary_meaning)
    WHERE owner_id IS NOT NULL AND status <> 'ARCHIVED';
CREATE INDEX words_hangul_trgm ON words USING gin (normalized_hangul public.gin_trgm_ops);

CREATE TABLE word_meanings (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    word_id uuid NOT NULL REFERENCES words(id),
    meaning_vi varchar(240) NOT NULL,
    normalized_meaning varchar(240) NOT NULL,
    sort_order integer NOT NULL,
    active boolean NOT NULL DEFAULT true,
    UNIQUE (word_id, normalized_meaning),
    UNIQUE (word_id, id)
);
CREATE INDEX word_meanings_search_trgm ON word_meanings USING gin (normalized_meaning public.gin_trgm_ops) WHERE active;

CREATE TABLE word_examples (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    word_id uuid NOT NULL REFERENCES words(id),
    sentence_ko varchar(250) NOT NULL,
    translation_vi varchar(250) NOT NULL,
    sort_order integer NOT NULL
);
CREATE INDEX word_examples_word_idx ON word_examples(word_id, sort_order);

CREATE TABLE word_categories (
    word_id uuid REFERENCES words(id),
    category_id uuid REFERENCES categories(id),
    PRIMARY KEY (word_id, category_id)
);
CREATE INDEX word_categories_reversed_idx ON word_categories(category_id, word_id);

CREATE TABLE word_favorites (
    user_id uuid REFERENCES users(id) ON DELETE CASCADE,
    word_id uuid REFERENCES words(id),
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, word_id)
);

CREATE TABLE decks (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id uuid REFERENCES users(id),
    author_id uuid REFERENCES users(id),
    category_id uuid REFERENCES categories(id),
    cover_media_id uuid REFERENCES media_assets(id),
    title varchar(100) NOT NULL,
    description varchar(600),
    level varchar(16) NOT NULL CHECK (level IN ('BEGINNER','INTERMEDIATE','ADVANCED')),
    visibility varchar(20) NOT NULL CHECK (visibility IN ('PRIVATE','PUBLIC','PUBLISHED_CATALOG')),
    publication_status varchar(12) NOT NULL CHECK (publication_status IN ('DRAFT','IN_REVIEW','PUBLISHED','ARCHIVED')),
    access_type varchar(4) NOT NULL DEFAULT 'FREE' CHECK (access_type IN ('FREE','PAID')),
    version integer NOT NULL DEFAULT 1,
    updated_at timestamptz NOT NULL DEFAULT now(),
    CHECK ((owner_id IS NOT NULL AND visibility = 'PRIVATE' AND access_type = 'FREE')
        OR (owner_id IS NULL AND visibility <> 'PRIVATE'))
);
CREATE INDEX decks_owner_idx ON decks(owner_id, updated_at DESC);
CREATE INDEX decks_cover_idx ON decks(cover_media_id) WHERE cover_media_id IS NOT NULL;

CREATE TABLE cards (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id uuid REFERENCES users(id),
    word_id uuid REFERENCES words(id),
    meaning_id uuid,
    direction varchar(5) NOT NULL CHECK (direction IN ('KO_VI','VI_KO')),
    front varchar(250) NOT NULL,
    back varchar(250) NOT NULL,
    example_ko varchar(250),
    example_vi varchar(250),
    FOREIGN KEY (word_id, meaning_id) REFERENCES word_meanings(word_id, id),
    CHECK (meaning_id IS NULL OR word_id IS NOT NULL)
);
CREATE UNIQUE INDEX cards_canonical_unique ON cards(word_id, meaning_id, direction)
    WHERE owner_id IS NULL AND meaning_id IS NOT NULL;

CREATE TABLE deck_cards (
    deck_id uuid REFERENCES decks(id),
    card_id uuid REFERENCES cards(id),
    sort_order integer NOT NULL,
    preview boolean NOT NULL DEFAULT false,
    PRIMARY KEY (deck_id, card_id)
);
CREATE INDEX deck_cards_order_idx ON deck_cards(deck_id, sort_order, card_id);
CREATE INDEX deck_cards_card_idx ON deck_cards(card_id, deck_id);

CREATE TABLE user_decks (
    user_id uuid REFERENCES users(id) ON DELETE CASCADE,
    deck_id uuid REFERENCES decks(id),
    favorite boolean NOT NULL DEFAULT false,
    saved_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, deck_id)
);

-- Read contract consumed by the review module. The caller still enforces deck access.
CREATE VIEW study_deck_cards AS
SELECT dc.deck_id, dc.card_id, dc.sort_order, c.direction, c.front, c.back, c.example_ko, c.example_vi
FROM deck_cards dc JOIN cards c ON c.id = dc.card_id;

-- User-scoped decks for the default queue. Direct free catalog sessions check the deck separately.
CREATE VIEW study_library_decks AS
SELECT owner_id AS user_id, id AS deck_id
FROM decks WHERE owner_id IS NOT NULL AND publication_status = 'PUBLISHED'
UNION ALL
SELECT ud.user_id, ud.deck_id
FROM user_decks ud JOIN decks d ON d.id = ud.deck_id
WHERE d.owner_id IS NULL AND d.publication_status = 'PUBLISHED' AND d.access_type = 'FREE';

CREATE VIEW study_public_decks AS
SELECT id AS deck_id FROM decks
WHERE owner_id IS NULL AND publication_status = 'PUBLISHED' AND access_type = 'FREE';
