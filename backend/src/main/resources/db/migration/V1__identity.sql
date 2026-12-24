CREATE TABLE users (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    firebase_uid varchar(128) NOT NULL UNIQUE,
    email varchar(320),
    display_name varchar(80),
    role varchar(20) NOT NULL DEFAULT 'USER' CHECK (role IN ('USER', 'CONTENT_MANAGER', 'ADMIN')),
    status varchar(12) NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'SUSPENDED')),
    level varchar(16) CHECK (level IN ('BEGINNER', 'INTERMEDIATE', 'ADVANCED')),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE user_settings (
    user_id uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    daily_new_limit integer NOT NULL DEFAULT 15 CHECK (daily_new_limit BETWEEN 1 AND 100),
    daily_minutes_goal integer NOT NULL DEFAULT 20 CHECK (daily_minutes_goal BETWEEN 1 AND 180),
    timezone varchar(64) NOT NULL DEFAULT 'Asia/Ho_Chi_Minh',
    locale varchar(8) NOT NULL DEFAULT 'vi',
    reminders_enabled boolean NOT NULL DEFAULT false
);

CREATE TABLE user_devices (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    fcm_token text NOT NULL UNIQUE,
    platform varchar(10) NOT NULL CHECK (platform IN ('ANDROID', 'IOS', 'WEB')),
    last_seen_at timestamptz NOT NULL DEFAULT now(),
    active boolean NOT NULL DEFAULT true
);

CREATE INDEX user_devices_user_idx ON user_devices(user_id);
