CREATE TABLE tickets (
    id uuid PRIMARY KEY,
    asset_id uuid NOT NULL REFERENCES assets(id) ON DELETE RESTRICT,
    reporter_id uuid NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    assignee_id uuid REFERENCES users(id) ON DELETE RESTRICT,
    description varchar(4000) NOT NULL CHECK (btrim(description) <> ''),
    priority varchar(10) NOT NULL CHECK (priority IN ('NORMAL','HIGH')),
    status varchar(30) NOT NULL DEFAULT 'NEW'
        CHECK (status IN ('NEW','IN_PROGRESS','UNDER_WARRANTY','PENDING_CONFIRMATION','CLOSED')),
    created_at timestamptz NOT NULL,
    due_at timestamptz NOT NULL CHECK (due_at >= created_at),
    restored_at timestamptz CHECK (restored_at >= created_at),
    closed_at timestamptz CHECK (closed_at >= created_at),
    closed_by uuid REFERENCES users(id) ON DELETE RESTRICT,
    resolution text,
    version bigint NOT NULL DEFAULT 0,
    CHECK ((status = 'CLOSED' AND closed_at IS NOT NULL AND closed_by IS NOT NULL
        AND restored_at IS NOT NULL AND restored_at <= closed_at
        AND resolution IS NOT NULL AND btrim(resolution) <> '')
        OR (status <> 'CLOSED' AND closed_at IS NULL AND closed_by IS NULL))
);
CREATE INDEX ix_tickets_asset ON tickets(asset_id);
CREATE INDEX ix_tickets_reporter ON tickets(reporter_id);
CREATE INDEX ix_tickets_assignee ON tickets(assignee_id);
CREATE INDEX ix_tickets_open_due ON tickets(due_at) WHERE status <> 'CLOSED';

CREATE TABLE ticket_events (
    id uuid PRIMARY KEY,
    ticket_id uuid NOT NULL REFERENCES tickets(id) ON DELETE RESTRICT,
    actor_id uuid NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    event_type varchar(30) NOT NULL CHECK (event_type IN ('CREATED')),
    from_status varchar(30),
    to_status varchar(30) NOT NULL,
    occurred_at timestamptz NOT NULL,
    CHECK (event_type = 'CREATED' AND from_status IS NULL AND to_status = 'NEW'),
    UNIQUE(ticket_id, event_type)
);
CREATE INDEX ix_ticket_events_timeline ON ticket_events(ticket_id, occurred_at, id);
