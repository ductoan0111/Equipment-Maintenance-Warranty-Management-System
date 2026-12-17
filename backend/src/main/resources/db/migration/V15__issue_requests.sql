CREATE TABLE issue_requests (
 request_id uuid PRIMARY KEY,
 actor_id uuid NOT NULL REFERENCES users(id),
 ticket_id uuid NOT NULL REFERENCES tickets(id),
 part_id uuid NOT NULL REFERENCES parts(id),
 quantity integer NOT NULL CHECK(quantity>0),
 note varchar(1000),
 replacement_id uuid NOT NULL UNIQUE REFERENCES part_replacements(id),
 movement_id uuid NOT NULL UNIQUE REFERENCES stock_movements(id),
 remaining_stock integer NOT NULL CHECK(remaining_stock>=0),
 unit_price numeric(18,2) NOT NULL CHECK(unit_price>=0)
);
