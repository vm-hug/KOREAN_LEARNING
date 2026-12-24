CREATE TABLE media_assets (
    id uuid PRIMARY KEY,
    owner_id uuid NOT NULL REFERENCES users(id),
    public_id text NOT NULL UNIQUE,
    asset_id text,
    secure_url text,
    resource_type text NOT NULL DEFAULT 'image',
    delivery_type text NOT NULL DEFAULT 'authenticated',
    format text NOT NULL CHECK (format IN ('png', 'jpg', 'webp')),
    size_bytes bigint NOT NULL CHECK (size_bytes > 0),
    purpose varchar(20) NOT NULL CHECK (purpose IN ('AVATAR', 'DECK_COVER')),
    provider varchar(16) NOT NULL CHECK (provider IN ('local', 'cloudinary')),
    status varchar(16) NOT NULL CHECK (status IN ('PENDING', 'ACTIVE', 'DELETING', 'DELETED', 'FAILED')),
    created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE users ADD COLUMN avatar_media_id uuid REFERENCES media_assets(id);

CREATE INDEX media_assets_owner_idx ON media_assets(owner_id);
CREATE INDEX users_avatar_media_idx ON users(avatar_media_id) WHERE avatar_media_id IS NOT NULL;
