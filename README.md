# Smart Railway Reservation and Ticket Management System

A centralized reservation database (SQLite) for passengers, trains, routes, stations, schedules, seat availability, bookings, cancellations and payments. Prevents duplicate seat bookings and produces route-wise occupancy, passenger and revenue reports.

## ER overview
```
station 1--* route_stop *--1 train 1--* seat *--1 class_type
                              train 1--* train_run 1--* booking *--1 passenger
                              booking 1--1 payment ; booking 1--0..1 cancellation
```
| Table | Purpose |
|---|---|
| station, train, route_stop | stations; trains; ordered stops with timings and cumulative km |
| class_type, seat | classes with per-km rate; physical seats per train |
| train_run | one departure of a train on a date |
| passenger | passenger details |
| booking | ticket for one seat over a segment (from_seq -> to_seq) |
| payment, cancellation | payment per ticket; refund record on cancellation |

Normalised to 3NF; keys, `CHECK` and foreign key constraints enforce integrity.

## Key logic
- **No duplicate seat bookings:** trigger `trg_booking_validate` rejects a confirmed booking if the same seat on the same run has a confirmed ticket on an *overlapping segment*. The same seat can still be resold for non-overlapping legs (e.g. Delhi-Jhansi, then Jhansi-Nagpur). The trigger also checks that the seat belongs to the run's train and that both stops are on the route.
- **Fare:** distance between stops x class rate (`v_fare_quote`).
- **Cancellation:** `trg_booking_cancel` writes the refund and marks the payment `REFUNDED`. Charge is 10% (>=48h before departure), 25% (>=12h), 50% (>=4h), otherwise 100%. Cancelled tickets can't be revived (`trg_booking_no_revive`); the seat becomes free again.
- Booking + payment are done in one transaction (`railway.book`).

## Reports (views and queries)
`v_route_occupancy`, `v_revenue_report` (gross / refunded / net per train), `v_passenger_report`, `v_ticket`, plus seat availability and station boarding queries in `sql/reports.sql`.

## Run
```
python demo.py                                   # create DB, seed, demo bookings, reports
python -m unittest discover -s tests -t .        # 8 tests
sqlite3 railway.db < sql/schema.sql              # or use the SQL files directly
```
Python 3.8+, no dependencies. Files: `sql/schema.sql`, `sql/seed.sql`, `sql/reports.sql`, `railway.py`, `demo.py`, `tests/`.

## Possible extensions
Waiting list / RAC, multiple coaches per class pricing tiers, concurrency testing on a server DBMS (MySQL/PostgreSQL), web front end.
