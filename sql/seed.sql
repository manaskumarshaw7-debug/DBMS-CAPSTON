INSERT INTO station VALUES
 (1,'NDLS','New Delhi','Delhi'),(2,'AGC','Agra Cantt','Agra'),(3,'JHS','Jhansi Jn','Jhansi'),
 (4,'BPL','Bhopal Jn','Bhopal'),(5,'NGP','Nagpur Jn','Nagpur'),
 (6,'CSMT','Mumbai CSMT','Mumbai'),(7,'PUNE','Pune Jn','Pune'),(8,'SUR','Solapur','Solapur'),(9,'SBC','Bengaluru City','Bengaluru');

INSERT INTO train VALUES (1,'12001','Capital Express'),(2,'12002','Deccan Queen Express');

INSERT INTO route_stop VALUES
 (1,1,1,NULL,'06:00',0),(1,2,2,'08:30','08:35',195),(1,3,3,'11:00','11:05',403),
 (1,4,4,'14:10','14:15',702),(1,5,5,'20:00',NULL,1090),
 (2,1,6,NULL,'07:00',0),(2,2,7,'10:30','10:35',192),(2,3,8,'14:00','14:05',455),(2,4,9,'22:30',NULL,1000);

INSERT INTO class_type VALUES ('SL','Sleeper',0.60),('3A','AC 3-Tier',1.60),('2A','AC 2-Tier',2.30);

-- 2 coaches x 10 seats per train (S1 sleeper, B1 AC 3-tier)
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 10),
coach(ord, code, cls) AS (VALUES (1,'S1','SL'),(2,'B1','3A'))
INSERT INTO seat (train_id, coach, seat_no, class_code)
SELECT t.train_id, c.code, n.i, c.cls FROM train t, coach c, n ORDER BY t.train_id, c.ord, n.i;

INSERT INTO train_run VALUES
 (1,1,'2026-12-05','2026-12-05 06:00'),(2,1,'2026-12-06','2026-12-06 06:00'),
 (3,2,'2026-12-05','2026-12-05 07:00');

INSERT INTO passenger VALUES
 (1,'Aarav Sharma',29,'M','9810000001','aarav@example.com'),
 (2,'Priya Nair',34,'F','9810000002','priya@example.com'),
 (3,'Rohan Gupta',41,'M','9810000003','rohan@example.com'),
 (4,'Meera Iyer',23,'F','9810000004','meera@example.com'),
 (5,'Sanjay Patel',57,'M','9810000005','sanjay@example.com');

-- Seed bookings (fare from v_fare_quote). Seat 1 of train 1 = S1-1; seat 11 = B1-1.
INSERT INTO booking (passenger_id, run_id, seat_id, from_seq, to_seq, fare, booked_at)
SELECT 1,1,1,1,3,fare,'2026-11-20 10:00' FROM v_fare_quote WHERE train_id=1 AND from_seq=1 AND to_seq=3 AND class_code='SL';
INSERT INTO booking (passenger_id, run_id, seat_id, from_seq, to_seq, fare, booked_at)
SELECT 2,1,1,3,5,fare,'2026-11-21 11:00' FROM v_fare_quote WHERE train_id=1 AND from_seq=3 AND to_seq=5 AND class_code='SL';
INSERT INTO booking (passenger_id, run_id, seat_id, from_seq, to_seq, fare, booked_at)
SELECT 3,1,11,1,5,fare,'2026-11-22 09:30' FROM v_fare_quote WHERE train_id=1 AND from_seq=1 AND to_seq=5 AND class_code='3A';
INSERT INTO booking (passenger_id, run_id, seat_id, from_seq, to_seq, fare, booked_at)
SELECT 4,3,21,1,4,fare,'2026-11-23 15:00' FROM v_fare_quote WHERE train_id=2 AND from_seq=1 AND to_seq=4 AND class_code='SL';
INSERT INTO booking (passenger_id, run_id, seat_id, from_seq, to_seq, fare, booked_at)
SELECT 5,3,31,1,3,fare,'2026-11-24 12:00' FROM v_fare_quote WHERE train_id=2 AND from_seq=1 AND to_seq=3 AND class_code='3A';

INSERT INTO payment (pnr, amount, mode, paid_at)
SELECT pnr, fare, CASE pnr % 3 WHEN 0 THEN 'CARD' WHEN 1 THEN 'UPI' ELSE 'NETBANKING' END, booked_at FROM booking;
