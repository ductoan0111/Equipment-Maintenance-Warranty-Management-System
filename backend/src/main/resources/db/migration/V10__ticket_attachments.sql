CREATE TABLE ticket_attachments (
 id uuid PRIMARY KEY,
 ticket_id uuid NOT NULL REFERENCES tickets(id) ON DELETE RESTRICT,
 uploaded_by uuid NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
 storage_key varchar(50) NOT NULL UNIQUE,
 content_type varchar(30) NOT NULL CHECK (content_type IN ('image/png','image/jpeg')),
 size_bytes bigint NOT NULL CHECK (size_bytes > 0 AND size_bytes <= 5242880),
 created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX ix_ticket_attachments_ticket ON ticket_attachments(ticket_id,created_at,id);
