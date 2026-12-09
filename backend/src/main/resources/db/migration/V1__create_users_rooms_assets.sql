CREATE TABLE users (
    id uuid PRIMARY KEY,
    username varchar(100) NOT NULL UNIQUE CHECK (btrim(username) <> ''),
    full_name varchar(150) NOT NULL CHECK (btrim(full_name) <> ''),
    role varchar(10) NOT NULL CHECK (role IN ('USER', 'TECH', 'ADMIN')),
    active boolean NOT NULL DEFAULT true
);
CREATE TABLE rooms (
    id uuid PRIMARY KEY,
    code varchar(20) NOT NULL UNIQUE CHECK (btrim(code) <> ''),
    name varchar(100) NOT NULL CHECK (btrim(name) <> ''),
    manager_id uuid NOT NULL REFERENCES users(id) ON DELETE RESTRICT
);
CREATE TABLE assets (
    id uuid PRIMARY KEY,
    code varchar(30) NOT NULL UNIQUE CHECK (btrim(code) <> ''),
    name varchar(150) NOT NULL CHECK (btrim(name) <> ''),
    room_id uuid NOT NULL REFERENCES rooms(id) ON DELETE RESTRICT,
    serial_number varchar(100),
    warranty_end_date date,
    status varchar(20) NOT NULL DEFAULT 'ACTIVE'
        CHECK (status IN ('ACTIVE', 'REPORTED', 'MAINTENANCE'))
);

CREATE INDEX ix_rooms_manager ON rooms(manager_id);
CREATE INDEX ix_assets_room ON assets(room_id);
