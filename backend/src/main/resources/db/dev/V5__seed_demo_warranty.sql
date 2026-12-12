-- Development example only. Never overwrite a migrated/existing profile.
INSERT INTO warranties(id,asset_id,vendor,reference_number,end_date)
SELECT '50000000-0000-0000-0000-000000000012', id,
       'Nhà cung cấp minh họa (dữ liệu mẫu)', 'DEMO-PC012', DATE '2030-12-31'
FROM assets WHERE code='PC-012' AND deleted_at IS NULL
AND NOT EXISTS (SELECT 1 FROM warranties w WHERE w.asset_id=assets.id);
