CREATE TABLE part_replacements (
 id uuid PRIMARY KEY,
 ticket_id uuid NOT NULL REFERENCES tickets(id),
 movement_id uuid NOT NULL UNIQUE REFERENCES stock_movements(id)
);
CREATE INDEX ix_replacements_ticket ON part_replacements(ticket_id);
