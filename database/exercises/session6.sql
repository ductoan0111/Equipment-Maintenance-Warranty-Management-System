\pset pager off
\echo '1. SELECT: 6 thiet bi'
SELECT code, name, status FROM practice.assets ORDER BY code;
\echo '2. WHERE + JOIN: PC-012 thuoc LAB-A'
SELECT a.code, a.name, r.code AS room_code, r.name AS room_name, a.status
FROM practice.assets a JOIN practice.rooms r ON r.id = a.room_id
WHERE a.code = 'PC-012';
\echo '3. JOIN: danh sach thiet bi va phong'
SELECT a.code, a.name, r.code AS room_code
FROM practice.assets a JOIN practice.rooms r ON r.id = a.room_id
ORDER BY r.code, a.code;
\echo '4. LEFT JOIN + GROUP BY: LAB-A=3, LAB-B=2, LAB-C=1, LAB-D=0'
-- COUNT(a.id) khong dem dong NULL cua phong trong; COUNT(*) se dem sai thanh 1.
SELECT r.code AS room_code, COUNT(a.id) AS asset_count
FROM practice.rooms r LEFT JOIN practice.assets a ON a.room_id = r.id
GROUP BY r.id, r.code ORDER BY r.code;
\echo '5. HAVING: phong chua co thiet bi (LAB-D)'
SELECT r.code FROM practice.rooms r
LEFT JOIN practice.assets a ON a.room_id = r.id
GROUP BY r.id, r.code HAVING COUNT(a.id) = 0;
