-- Existing demo users remain usable as FK owners, without enabling default login.
ALTER TABLE users ADD COLUMN email varchar(254);
ALTER TABLE users ADD COLUMN password_hash varchar(100);
ALTER TABLE users ADD CONSTRAINT uq_users_email UNIQUE(email);
ALTER TABLE users ADD CONSTRAINT ck_users_email_normalized
    CHECK (email IS NULL OR (email = lower(btrim(email)) AND email <> ''));
ALTER TABLE users ADD CONSTRAINT ck_users_credentials_pair
    CHECK ((email IS NULL AND password_hash IS NULL) OR (email IS NOT NULL AND password_hash IS NOT NULL));
