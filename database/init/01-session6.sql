-- Schema thu nghiem buoi 6, tach khoi schema ung dung cua cac buoi sau.
BEGIN;
CREATE SCHEMA practice;
CREATE TABLE practice.rooms (
    id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code varchar(20) NOT NULL UNIQUE,
    name varchar(100) NOT NULL
);
CREATE TABLE practice.assets (
    id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code varchar(20) NOT NULL UNIQUE,
    name varchar(100) NOT NULL,
    room_id integer NOT NULL REFERENCES practice.rooms(id),
    status varchar(20) NOT NULL CHECK (status IN ('ACTIVE', 'REPORTED', 'MAINTENANCE'))
);
INSERT INTO practice.rooms (code, name) VALUES
('LAB-A', 'Phòng máy A'), ('LAB-B', 'Phòng máy B'),
('LAB-C', 'Phòng máy C'), ('LAB-D', 'Phòng máy D (chưa có thiết bị)');
INSERT INTO practice.assets (code, name, room_id, status)
SELECT v.code, v.name, r.id, v.status
FROM (VALUES
('PC-010', 'Máy tính Dell OptiPlex', 'LAB-A', 'ACTIVE'),
('PC-011', 'Máy tính HP ProDesk', 'LAB-A', 'ACTIVE'),
('PC-012', 'Máy tính Dell OptiPlex', 'LAB-A', 'REPORTED'),
('PC-013', 'Máy tính Lenovo ThinkCentre', 'LAB-B', 'MAINTENANCE'),
('PC-014', 'Máy tính HP ProDesk', 'LAB-B', 'ACTIVE'),
('PC-015', 'Máy tính Dell OptiPlex', 'LAB-C', 'ACTIVE')
) AS v(code, name, room_code, status)
JOIN practice.rooms r ON r.code = v.room_code;
COMMIT;
