-- Smart Railway Reservation and Ticket Management System (SQLite)
PRAGMA foreign_keys = ON;

CREATE TABLE station (
  station_id INTEGER PRIMARY KEY,
  code       TEXT NOT NULL UNIQUE,
  name       TEXT NOT NULL,
  city       TEXT NOT NULL
);

CREATE TABLE train (
  train_id INTEGER PRIMARY KEY,
  train_no TEXT NOT NULL UNIQUE,
  name     TEXT NOT NULL
);

-- Route = ordered stops of a train with schedule and cumulative distance
CREATE TABLE route_stop (
  train_id   INTEGER NOT NULL REFERENCES train(train_id),
  stop_seq   INTEGER NOT NULL CHECK (stop_seq >= 1),
  station_id INTEGER NOT NULL REFERENCES station(station_id),
  arr_time   TEXT,            -- HH:MM (NULL at origin)
  dep_time   TEXT,            -- HH:MM (NULL at terminus)
  dist_km    INTEGER NOT NULL CHECK (dist_km >= 0),
  PRIMARY KEY (train_id, stop_seq),
  UNIQUE (train_id, station_id)
);

CREATE TABLE class_type (
  class_code  TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  rate_per_km REAL NOT NULL CHECK (rate_per_km > 0)
);

CREATE TABLE seat (
  seat_id    INTEGER PRIMARY KEY,
  train_id   INTEGER NOT NULL REFERENCES train(train_id),
  coach      TEXT NOT NULL,
  seat_no    INTEGER NOT NULL,
  class_code TEXT NOT NULL REFERENCES class_type(class_code),
  UNIQUE (train_id, coach, seat_no)
);

-- One physical departure of a train on a date
CREATE TABLE train_run (
  run_id       INTEGER PRIMARY KEY,
  train_id     INTEGER NOT NULL REFERENCES train(train_id),
  run_date     TEXT NOT NULL,              -- YYYY-MM-DD
  departure_ts TEXT NOT NULL,              -- YYYY-MM-DD HH:MM at origin
  UNIQUE (train_id, run_date)
);

CREATE TABLE passenger (
  passenger_id INTEGER PRIMARY KEY,
  name   TEXT NOT NULL,
  age    INTEGER NOT NULL CHECK (age BETWEEN 0 AND 120),
  gender TEXT NOT NULL CHECK (gender IN ('M','F','O')),
  phone  TEXT NOT NULL,
  email  TEXT UNIQUE
);

CREATE TABLE booking (
  pnr          INTEGER PRIMARY KEY AUTOINCREMENT,
  passenger_id INTEGER NOT NULL REFERENCES passenger(passenger_id),
  run_id       INTEGER NOT NULL REFERENCES train_run(run_id),
  seat_id      INTEGER NOT NULL REFERENCES seat(seat_id),
  from_seq     INTEGER NOT NULL,           -- boarding stop_seq
  to_seq       INTEGER NOT NULL,           -- alighting stop_seq
  fare         REAL NOT NULL CHECK (fare >= 0),
  status       TEXT NOT NULL DEFAULT 'CONFIRMED' CHECK (status IN ('CONFIRMED','CANCELLED')),
  booked_at    TEXT NOT NULL DEFAULT (datetime('now')),
  cancelled_at TEXT,
  CHECK (from_seq < to_seq)
);
CREATE INDEX idx_booking_run_seat ON booking(run_id, seat_id, status);
CREATE INDEX idx_booking_passenger ON booking(passenger_id);

CREATE TABLE payment (
  payment_id INTEGER PRIMARY KEY,
  pnr        INTEGER NOT NULL UNIQUE REFERENCES booking(pnr),
  amount     REAL NOT NULL CHECK (amount >= 0),
  mode       TEXT NOT NULL CHECK (mode IN ('UPI','CARD','NETBANKING','CASH')),
  status     TEXT NOT NULL DEFAULT 'PAID' CHECK (status IN ('PAID','REFUNDED')),
  paid_at    TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE cancellation (
  pnr           INTEGER PRIMARY KEY REFERENCES booking(pnr),
  cancelled_at  TEXT NOT NULL,
  hours_before  REAL NOT NULL,
  refund_amount REAL NOT NULL,
  charge        REAL NOT NULL
);

-- ---------------------------------------------------------------- TRIGGERS
-- Reject bookings for a seat that is already taken on any overlapping segment
-- (the same seat may be re-sold for non-overlapping legs of the journey).
CREATE TRIGGER trg_booking_validate
BEFORE INSERT ON booking
BEGIN
  SELECT RAISE(ABORT, 'Seat does not belong to the train of this run')
  WHERE (SELECT train_id FROM seat WHERE seat_id = NEW.seat_id)
     IS NOT (SELECT train_id FROM train_run WHERE run_id = NEW.run_id);

  SELECT RAISE(ABORT, 'Boarding/alighting stop not on train route')
  WHERE (SELECT COUNT(*) FROM route_stop rs JOIN train_run r ON r.train_id = rs.train_id
         WHERE r.run_id = NEW.run_id AND rs.stop_seq IN (NEW.from_seq, NEW.to_seq)) < 2;

  SELECT RAISE(ABORT, 'Duplicate booking: seat already reserved for an overlapping segment')
  WHERE EXISTS (SELECT 1 FROM booking b
                WHERE b.run_id = NEW.run_id AND b.seat_id = NEW.seat_id
                  AND b.status = 'CONFIRMED'
                  AND b.from_seq < NEW.to_seq AND NEW.from_seq < b.to_seq)
    AND NEW.status = 'CONFIRMED';
END;

-- A cancelled ticket can never be revived (book again instead)
CREATE TRIGGER trg_booking_no_revive
BEFORE UPDATE OF status ON booking
WHEN OLD.status = 'CANCELLED' AND NEW.status <> 'CANCELLED'
BEGIN
  SELECT RAISE(ABORT, 'Cancelled booking cannot be reactivated');
END;

-- Cancellation policy: >=48h -> 10% charge, >=12h -> 25%, >=4h -> 50%, else 100%
CREATE TRIGGER trg_booking_cancel
AFTER UPDATE OF status ON booking
WHEN OLD.status = 'CONFIRMED' AND NEW.status = 'CANCELLED'
BEGIN
  INSERT INTO cancellation (pnr, cancelled_at, hours_before, refund_amount, charge)
  SELECT NEW.pnr, NEW.cancelled_at, h,
         ROUND(NEW.fare * (1 - CASE WHEN h >= 48 THEN 0.10 WHEN h >= 12 THEN 0.25
                                    WHEN h >= 4 THEN 0.50 ELSE 1.0 END), 2),
         ROUND(NEW.fare * CASE WHEN h >= 48 THEN 0.10 WHEN h >= 12 THEN 0.25
                               WHEN h >= 4 THEN 0.50 ELSE 1.0 END, 2)
  FROM (SELECT (julianday(r.departure_ts) - julianday(NEW.cancelled_at)) * 24.0 AS h
        FROM train_run r WHERE r.run_id = NEW.run_id);
  UPDATE payment SET status = 'REFUNDED' WHERE pnr = NEW.pnr;
END;

-- ------------------------------------------------------------------- VIEWS
-- Fare quote for a segment: distance between stops x class rate
CREATE VIEW v_fare_quote AS
SELECT a.train_id, a.stop_seq AS from_seq, b.stop_seq AS to_seq, ct.class_code,
       ROUND((b.dist_km - a.dist_km) * ct.rate_per_km, 2) AS fare
FROM route_stop a
JOIN route_stop b ON b.train_id = a.train_id AND b.stop_seq > a.stop_seq
CROSS JOIN class_type ct;

-- Human-readable ticket
CREATE VIEW v_ticket AS
SELECT b.pnr, p.name AS passenger, t.train_no, t.name AS train, r.run_date,
       s1.code AS from_stn, s2.code AS to_stn, st.coach, st.seat_no, st.class_code,
       b.fare, b.status
FROM booking b
JOIN passenger p ON p.passenger_id = b.passenger_id
JOIN train_run r ON r.run_id = b.run_id
JOIN train t ON t.train_id = r.train_id
JOIN seat st ON st.seat_id = b.seat_id
JOIN route_stop f ON f.train_id = t.train_id AND f.stop_seq = b.from_seq
JOIN route_stop g ON g.train_id = t.train_id AND g.stop_seq = b.to_seq
JOIN station s1 ON s1.station_id = f.station_id
JOIN station s2 ON s2.station_id = g.station_id;

-- Route-wise occupancy per run: confirmed tickets vs. seats
CREATE VIEW v_route_occupancy AS
SELECT r.run_id, t.train_no, t.name AS train, r.run_date,
       (SELECT COUNT(*) FROM seat s WHERE s.train_id = t.train_id) AS total_seats,
       COUNT(b.pnr) AS confirmed_tickets,
       ROUND(100.0 * COUNT(b.pnr) /
             (SELECT COUNT(*) FROM seat s WHERE s.train_id = t.train_id), 1) AS occupancy_pct
FROM train_run r
JOIN train t ON t.train_id = r.train_id
LEFT JOIN booking b ON b.run_id = r.run_id AND b.status = 'CONFIRMED'
GROUP BY r.run_id;

-- Revenue per train: collected, refunded, net
CREATE VIEW v_revenue_report AS
SELECT t.train_no, t.name AS train,
       COUNT(p.payment_id) AS payments,
       ROUND(SUM(p.amount), 2) AS gross_collected,
       ROUND(COALESCE(SUM(c.refund_amount), 0), 2) AS refunded,
       ROUND(SUM(p.amount) - COALESCE(SUM(c.refund_amount), 0), 2) AS net_revenue
FROM payment p
JOIN booking b ON b.pnr = p.pnr
JOIN train_run r ON r.run_id = b.run_id
JOIN train t ON t.train_id = r.train_id
LEFT JOIN cancellation c ON c.pnr = p.pnr
GROUP BY t.train_id;

-- Passenger report: trips and spend
CREATE VIEW v_passenger_report AS
SELECT p.passenger_id, p.name,
       SUM(b.status = 'CONFIRMED') AS active_tickets,
       SUM(b.status = 'CANCELLED') AS cancelled_tickets,
       ROUND(COALESCE(SUM(CASE WHEN b.status = 'CONFIRMED' THEN b.fare END), 0), 2) AS amount_spent
FROM passenger p LEFT JOIN booking b ON b.passenger_id = p.passenger_id
GROUP BY p.passenger_id;
