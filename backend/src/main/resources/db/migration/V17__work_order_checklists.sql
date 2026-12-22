-- A draft plan may not have its first scheduled date yet.
ALTER TABLE maintenance.maintenance_plans ALTER COLUMN next_due_date DROP NOT NULL;
CREATE TABLE maintenance.work_order_checklist_items (
    id uuid PRIMARY KEY,
    work_order_id uuid NOT NULL REFERENCES maintenance.work_orders(id),
    position integer NOT NULL CHECK(position > 0),
    description varchar(500) NOT NULL CHECK(btrim(description) <> ''),
    required boolean NOT NULL,
    completed boolean NOT NULL DEFAULT false,
    completed_by uuid REFERENCES maintenance.users(id),
    completed_at timestamptz,
    UNIQUE(work_order_id,position),
    CHECK ((completed AND completed_by IS NOT NULL AND completed_at IS NOT NULL)
        OR (NOT completed AND completed_by IS NULL AND completed_at IS NULL))
);
