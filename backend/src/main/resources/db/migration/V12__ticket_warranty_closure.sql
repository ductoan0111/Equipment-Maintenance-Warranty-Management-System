ALTER TABLE tickets ADD COLUMN repair_route varchar(20) CHECK(repair_route IN ('INTERNAL','WARRANTY'));
UPDATE tickets SET repair_route='INTERNAL' WHERE status<>'NEW';
ALTER TABLE ticket_events DROP CONSTRAINT ck_ticket_event_transition;
ALTER TABLE ticket_events ADD CONSTRAINT ck_ticket_event_transition CHECK (
 (event_type='CREATED' AND from_status IS NULL AND to_status='NEW') OR
 (event_type='ASSIGNED' AND from_status='NEW' AND to_status='NEW' AND assignee_id IS NOT NULL) OR
 (event_type='STARTED' AND from_status='NEW' AND to_status='IN_PROGRESS') OR
 (event_type='RESTORED' AND from_status IN ('IN_PROGRESS','UNDER_WARRANTY') AND to_status='PENDING_CONFIRMATION' AND note IS NOT NULL AND btrim(note)<>'') OR
 (event_type='SENT_WARRANTY' AND from_status='NEW' AND to_status='UNDER_WARRANTY') OR
 (event_type='CLOSED' AND from_status='PENDING_CONFIRMATION' AND to_status='CLOSED')
);
