-- Dung cho bo du lieu mau ban dau cua buoi 6.
DO $$
DECLARE actual_counts integer[];
BEGIN
  IF (SELECT count(*) FROM practice.assets) <> 6 THEN
    RAISE EXCEPTION 'Expected 6 assets';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM practice.assets a JOIN practice.rooms r ON r.id = a.room_id
    WHERE a.code = 'PC-012' AND r.code = 'LAB-A' AND a.status = 'REPORTED'
  ) THEN RAISE EXCEPTION 'PC-012 must belong to LAB-A and be REPORTED'; END IF;
  SELECT array_agg(n ORDER BY code) INTO actual_counts FROM (
    SELECT r.code, count(a.id)::integer AS n
    FROM practice.rooms r LEFT JOIN practice.assets a ON a.room_id = r.id
    GROUP BY r.id, r.code
  ) counts;
  IF actual_counts IS DISTINCT FROM ARRAY[3,2,1,0] THEN
    RAISE EXCEPTION 'Expected room counts 3,2,1,0; got %', actual_counts;
  END IF;
  RAISE NOTICE 'PASS: 6 assets, PC-012 in LAB-A, room counts 3/2/1/0';
END $$;
