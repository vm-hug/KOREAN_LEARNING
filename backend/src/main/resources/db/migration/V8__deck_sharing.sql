ALTER TABLE decks ADD COLUMN allow_copy boolean NOT NULL DEFAULT false;

ALTER TABLE decks ADD CONSTRAINT copy_only_shared_free_decks
    CHECK (NOT allow_copy OR (owner_id IS NULL AND access_type = 'FREE'));

UPDATE decks SET allow_copy = true WHERE id = '63f2dd20-94c9-4fd9-96f8-c9be3a103128';
