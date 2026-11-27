-- Parameterised/ad-hoc queries (SQLite). Run via demo.py or sqlite3.

-- 1. Seat availability for a run and segment (:run_id, :from_seq, :to_seq, :class)
SELECT s.seat_id, s.coach, s.seat_no
FROM seat s JOIN train_run r ON r.train_id = s.train_id
WHERE r.run_id = :run_id AND s.class_code = :class
  AND NOT EXISTS (SELECT 1 FROM booking b
                  WHERE b.run_id = r.run_id AND b.seat_id = s.seat_id AND b.status = 'CONFIRMED'
                    AND b.from_seq < :to_seq AND :from_seq < b.to_seq)
ORDER BY s.coach, s.seat_no;

-- 2. Route-wise occupancy
SELECT * FROM v_route_occupancy;

-- 3. Revenue report
SELECT * FROM v_revenue_report;

-- 4. Passenger report
SELECT * FROM v_passenger_report;

-- 5. Cancellation summary
SELECT pnr, hours_before, charge, refund_amount FROM cancellation;

-- 6. Station-wise boarding counts
SELECT st.code, COUNT(*) AS boardings
FROM booking b JOIN train_run r ON r.run_id = b.run_id
JOIN route_stop rs ON rs.train_id = r.train_id AND rs.stop_seq = b.from_seq
JOIN station st ON st.station_id = rs.station_id
WHERE b.status = 'CONFIRMED' GROUP BY st.code ORDER BY boardings DESC;
