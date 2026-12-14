ALTER TABLE maintenance.users ADD COLUMN password_version integer NOT NULL DEFAULT 0;
CREATE TABLE maintenance.password_resets (
    user_id uuid PRIMARY KEY REFERENCES maintenance.users(id) ON DELETE CASCADE,
    token_hash char(64) NOT NULL UNIQUE,
    expires_at timestamptz NOT NULL,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);
