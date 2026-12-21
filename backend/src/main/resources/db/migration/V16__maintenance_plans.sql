CREATE TABLE maintenance.maintenance_plans (
    id uuid PRIMARY KEY,
    asset_id uuid NOT NULL REFERENCES maintenance.assets(id),
    name varchar(150) NOT NULL CHECK (btrim(name) <> ''),
    interval_days integer NOT NULL CHECK (interval_days BETWEEN 1 AND 3650),
    next_due_date date NOT NULL CHECK (next_due_date BETWEEN DATE '2000-01-01' AND DATE '9990-12-31'),
    assignee_id uuid NOT NULL REFERENCES maintenance.users(id),
    active boolean NOT NULL DEFAULT true,
    created_by uuid NOT NULL REFERENCES maintenance.users(id),
    created_at timestamptz NOT NULL,
    version bigint NOT NULL DEFAULT 0
);
CREATE INDEX maintenance_plans_due_idx ON maintenance.maintenance_plans(next_due_date,id) WHERE active;
CREATE INDEX maintenance_plans_assignee_idx ON maintenance.maintenance_plans(assignee_id,id);

-- Checklist template belonging to a plan. Execution snapshots are added with the job.
CREATE TABLE maintenance.checklist_items (
    id uuid PRIMARY KEY,
    plan_id uuid NOT NULL REFERENCES maintenance.maintenance_plans(id),
    position integer NOT NULL CHECK (position > 0),
    description varchar(500) NOT NULL CHECK (btrim(description) <> ''),
    required boolean NOT NULL,
    UNIQUE(plan_id,position)
);

-- Structure for session 32. Session 31 does not generate work orders yet.
CREATE TABLE maintenance.work_orders (
    id uuid PRIMARY KEY,
    plan_id uuid NOT NULL REFERENCES maintenance.maintenance_plans(id),
    asset_id uuid NOT NULL REFERENCES maintenance.assets(id),
    assignee_id uuid NOT NULL REFERENCES maintenance.users(id),
    scheduled_for date NOT NULL,
    status varchar(20) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING','IN_PROGRESS','COMPLETED')),
    created_at timestamptz NOT NULL,
    completed_at timestamptz,
    version bigint NOT NULL DEFAULT 0,
    UNIQUE(plan_id,scheduled_for),
    CHECK ((status='COMPLETED') = (completed_at IS NOT NULL))
);
CREATE INDEX work_orders_assignee_date_idx ON maintenance.work_orders(assignee_id,scheduled_for);
