CREATE TABLE parts (
 id uuid PRIMARY KEY,
 code varchar(30) NOT NULL UNIQUE CHECK(btrim(code)<>''),
 name varchar(150) NOT NULL CHECK(btrim(name)<>''),
 unit varchar(30) NOT NULL CHECK(btrim(unit)<>''),
 stock integer NOT NULL DEFAULT 0 CHECK(stock>=0)
);
CREATE TABLE stock_movements (
 id uuid PRIMARY KEY,
 part_id uuid NOT NULL REFERENCES parts(id),
 movement_type varchar(3) NOT NULL CHECK(movement_type IN ('IN','OUT')),
 quantity integer NOT NULL CHECK(quantity>0),
 unit_price numeric(18,2) NOT NULL CHECK(unit_price>=0),
 actor_id uuid NOT NULL REFERENCES users(id),
 occurred_at timestamptz NOT NULL,
 note varchar(1000)
);
CREATE INDEX ix_stock_movements_part_time ON stock_movements(part_id,occurred_at,id);
