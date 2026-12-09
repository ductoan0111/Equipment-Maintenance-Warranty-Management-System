-- Chay sau session7.sql trong schema tam, cung transaction; cuoi cung ROLLBACK.
INSERT INTO users(id, username, full_name, role) VALUES
('00000000-0000-0000-0000-000000000001','admin_demo','Admin demo','ADMIN'),
('00000000-0000-0000-0000-000000000002','user_demo','User demo','USER');
INSERT INTO rooms(id, code, name, manager_id) VALUES
('00000000-0000-0000-0000-000000000010','LAB-A','Phong A','00000000-0000-0000-0000-000000000001'),
('00000000-0000-0000-0000-000000000011','LAB-D','Phong trong','00000000-0000-0000-0000-000000000001');
INSERT INTO assets(id, code, name, room_id) VALUES
('00000000-0000-0000-0000-000000000020','PC-012','May demo','00000000-0000-0000-0000-000000000010');
INSERT INTO tickets(id, asset_id, reporter_id, description, priority, due_at)
SELECT id, '00000000-0000-0000-0000-000000000020',
'00000000-0000-0000-0000-000000000002','Mat tin hieu','HIGH',CURRENT_TIMESTAMP + interval '4 hours'
FROM unnest(ARRAY['00000000-0000-0000-0000-000000000030'::uuid,
                 '00000000-0000-0000-0000-000000000031'::uuid]) AS id;
DO $$
BEGIN
 IF (SELECT count(*) FROM rooms r JOIN assets a ON a.room_id=r.id
     JOIN tickets t ON t.asset_id=a.id WHERE r.code='LAB-A' AND a.code='PC-012') <> 2
 THEN RAISE EXCEPTION 'Expected two tickets for PC-012 in LAB-A'; END IF;
 IF (SELECT count(a.id) FROM rooms r LEFT JOIN assets a ON a.room_id=r.id WHERE r.code='LAB-D') <> 0
 THEN RAISE EXCEPTION 'Empty room count failed'; END IF;
 BEGIN
  INSERT INTO assets(id,code,name,room_id) VALUES
  ('00000000-0000-0000-0000-000000000021','PC-012','Duplicate','00000000-0000-0000-0000-000000000010');
  RAISE EXCEPTION 'Duplicate code accepted';
 EXCEPTION WHEN unique_violation THEN NULL; END;
 BEGIN
  UPDATE assets SET room_id='00000000-0000-0000-0000-000000000099';
  RAISE EXCEPTION 'Invalid room accepted';
 EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN
  UPDATE tickets SET status='INVALID';
  RAISE EXCEPTION 'Invalid status accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
  UPDATE tickets SET status='CLOSED';
  RAISE EXCEPTION 'Incomplete closure accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
  UPDATE tickets SET due_at=created_at-interval '1 hour';
  RAISE EXCEPTION 'Invalid due date accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
  UPDATE tickets SET description=NULL;
  RAISE EXCEPTION 'Missing description accepted';
 EXCEPTION WHEN not_null_violation THEN NULL; END;
 BEGIN
  DELETE FROM assets;
  RAISE EXCEPTION 'Deletion of referenced asset accepted';
 EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 UPDATE tickets SET status='CLOSED', restored_at=created_at+interval '1 hour',
 closed_at=created_at+interval '2 hours', closed_by='00000000-0000-0000-0000-000000000001',
 resolution='Da sua va xac nhan';
 IF (SELECT count(*) FROM tickets WHERE status='CLOSED') <> 2 THEN
  RAISE EXCEPTION 'Valid closure failed'; END IF;
 RAISE NOTICE 'PASS: relationship traversal, empty room, UNIQUE, FK, status, closure, dates, NOT NULL, delete restriction, valid closure';
END $$;
