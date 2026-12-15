ALTER TABLE ticket_events DROP CONSTRAINT ticket_events_event_type_check;
ALTER TABLE ticket_events DROP CONSTRAINT ticket_events_check;
ALTER TABLE ticket_events DROP CONSTRAINT ticket_events_ticket_id_event_type_key;
ALTER TABLE ticket_events ADD COLUMN sequence_no bigint;
WITH numbered AS (
 SELECT id,row_number() OVER (PARTITION BY ticket_id ORDER BY occurred_at,id) AS n FROM ticket_events
) UPDATE ticket_events e SET sequence_no=n.n FROM numbered n WHERE e.id=n.id;
ALTER TABLE ticket_events ALTER COLUMN sequence_no SET NOT NULL;
-- Existing creation code inserts the first event without specifying a sequence.
ALTER TABLE ticket_events ALTER COLUMN sequence_no SET DEFAULT 1;
ALTER TABLE ticket_events ADD COLUMN assignee_id uuid REFERENCES users(id) ON DELETE RESTRICT;
ALTER TABLE ticket_events ADD COLUMN note varchar(4000);
ALTER TABLE ticket_events ADD CONSTRAINT uq_ticket_event_sequence UNIQUE(ticket_id,sequence_no);
ALTER TABLE ticket_events ADD CONSTRAINT ck_ticket_event_sequence CHECK(sequence_no>0);
ALTER TABLE ticket_events ADD CONSTRAINT ck_ticket_event_transition CHECK (
 (event_type='CREATED' AND from_status IS NULL AND to_status='NEW') OR
 (event_type='ASSIGNED' AND from_status='NEW' AND to_status='NEW' AND assignee_id IS NOT NULL) OR
 (event_type='STARTED' AND from_status='NEW' AND to_status='IN_PROGRESS') OR
 (event_type='RESTORED' AND from_status='IN_PROGRESS' AND to_status='PENDING_CONFIRMATION' AND note IS NOT NULL AND btrim(note)<>'')
);
