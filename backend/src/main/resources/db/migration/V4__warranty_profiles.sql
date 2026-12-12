CREATE TABLE warranties (
    id uuid PRIMARY KEY,
    asset_id uuid NOT NULL UNIQUE REFERENCES assets(id) ON DELETE RESTRICT,
    vendor varchar(150) CHECK (vendor IS NULL OR btrim(vendor) <> ''),
    reference_number varchar(100),
    end_date date
);
-- Preserve existing dates, including those belonging to soft-deleted assets.
INSERT INTO warranties (id, asset_id, end_date)
SELECT id, id, warranty_end_date FROM assets WHERE warranty_end_date IS NOT NULL;
ALTER TABLE assets DROP COLUMN warranty_end_date;
