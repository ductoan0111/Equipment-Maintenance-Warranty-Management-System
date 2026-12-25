CREATE TABLE maintenance.notification_jobs (
    id uuid PRIMARY KEY,
    event_key varchar(220) NOT NULL,
    recipient_id uuid NOT NULL REFERENCES maintenance.users(id),
    kind varchar(40) NOT NULL,
    title varchar(200) NOT NULL,
    message text NOT NULL,
    target_path varchar(100) NOT NULL,
    status varchar(20) NOT NULL DEFAULT 'PENDING' CHECK(status IN ('PENDING','DELIVERED','FAILED')),
    attempts integer NOT NULL DEFAULT 0 CHECK(attempts>=0),
    available_at timestamptz NOT NULL DEFAULT now(),
    created_at timestamptz NOT NULL DEFAULT now(),
    delivered_at timestamptz,
    last_error varchar(100),
    UNIQUE(event_key,recipient_id)
);
CREATE INDEX notification_jobs_pending_idx ON maintenance.notification_jobs(available_at,id) WHERE status='PENDING';
CREATE TABLE maintenance.notifications (
    id uuid PRIMARY KEY,
    job_id uuid NOT NULL UNIQUE REFERENCES maintenance.notification_jobs(id),
    recipient_id uuid NOT NULL REFERENCES maintenance.users(id),
    kind varchar(40) NOT NULL,
    title varchar(200) NOT NULL,
    message text NOT NULL,
    target_path varchar(100) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    read_at timestamptz
);
CREATE INDEX notifications_recipient_idx ON maintenance.notifications(recipient_id,created_at DESC,id);
