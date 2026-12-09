-- Ban thiet ke buoi 7. Chua phai migration cua ung dung.
-- UUID duoc backend sinh; schema do nguoi chay chon bang search_path.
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
CREATE TABLE tickets (
    id uuid PRIMARY KEY,
    asset_id uuid NOT NULL REFERENCES assets(id) ON DELETE RESTRICT,
    reporter_id uuid NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    assignee_id uuid REFERENCES users(id) ON DELETE RESTRICT,
    description text NOT NULL CHECK (btrim(description) <> ''),
    priority varchar(10) NOT NULL CHECK (priority IN ('NORMAL', 'HIGH')),
    status varchar(30) NOT NULL DEFAULT 'NEW'
        CHECK (status IN ('NEW', 'IN_PROGRESS', 'UNDER_WARRANTY', 'PENDING_CONFIRMATION', 'CLOSED')),
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    due_at timestamptz NOT NULL,
    restored_at timestamptz,
    closed_at timestamptz,
    closed_by uuid REFERENCES users(id) ON DELETE RESTRICT,
    resolution text,
    CHECK (due_at >= created_at),
    CHECK (restored_at IS NULL OR restored_at >= created_at),
    CHECK (closed_at IS NULL OR closed_at >= created_at),
    CHECK ((status = 'CLOSED' AND closed_at IS NOT NULL AND closed_by IS NOT NULL
            AND restored_at IS NOT NULL AND restored_at <= closed_at
            AND resolution IS NOT NULL AND btrim(resolution) <> '')
        OR (status <> 'CLOSED' AND closed_at IS NULL AND closed_by IS NULL))
);
CREATE INDEX ix_rooms_manager ON rooms(manager_id);
CREATE INDEX ix_assets_room ON assets(room_id);
CREATE INDEX ix_tickets_asset ON tickets(asset_id);
CREATE INDEX ix_tickets_reporter ON tickets(reporter_id);
CREATE INDEX ix_tickets_assignee ON tickets(assignee_id);
CREATE INDEX ix_tickets_closed_by ON tickets(closed_by);
