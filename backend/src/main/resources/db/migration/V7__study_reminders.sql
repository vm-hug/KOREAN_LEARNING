ALTER TABLE user_settings
    ADD COLUMN quiet_start time,
    ADD COLUMN quiet_end time,
    ADD CONSTRAINT user_settings_quiet_hours CHECK (
        (quiet_start IS NULL AND quiet_end IS NULL)
        OR (quiet_start IS NOT NULL AND quiet_end IS NOT NULL AND quiet_start <> quiet_end));

CREATE TABLE study_reminders (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    local_time time NOT NULL,
    weekdays smallint NOT NULL CHECK (weekdays BETWEEN 1 AND 127),
    timezone varchar(64) NOT NULL,
    quiet_start time,
    quiet_end time,
    enabled boolean NOT NULL,
    next_run_at timestamptz
);
CREATE INDEX study_reminders_due_idx ON study_reminders(next_run_at) WHERE enabled;
CREATE INDEX study_reminders_user_idx ON study_reminders(user_id);

CREATE TABLE study_notifications (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reminder_id uuid REFERENCES study_reminders(id) ON DELETE SET NULL,
    occurrence_key text NOT NULL UNIQUE,
    occurrence_at timestamptz NOT NULL,
    status varchar(16) NOT NULL CHECK (status IN ('PENDING','SENDING','SENT','PARTIAL','IN_APP','FAILED','SKIPPED')),
    updated_at timestamptz NOT NULL,
    sent_at timestamptz
);
CREATE INDEX study_notifications_user_idx ON study_notifications(user_id, occurrence_at DESC);
CREATE INDEX study_notifications_delivery_idx ON study_notifications(status, occurrence_at);
