"""Thin Python layer over the SQL schema: create DB, search, book, cancel."""
import sqlite3
from pathlib import Path

ROOT = Path(__file__).parent


def connect(path=":memory:", seed=True):
    db = sqlite3.connect(path)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA foreign_keys = ON")
    db.executescript((ROOT / "sql/schema.sql").read_text())
    if seed:
        db.executescript((ROOT / "sql/seed.sql").read_text())
    return db


def available_seats(db, run_id, from_seq, to_seq, cls):
    q = (ROOT / "sql/reports.sql").read_text().split(";")[0]
    return db.execute(q, dict(run_id=run_id, from_seq=from_seq, to_seq=to_seq, **{"class": cls})).fetchall()


def book(db, passenger_id, run_id, seat_id, from_seq, to_seq, mode="UPI", when=None):
    """Book + pay atomically. Raises sqlite3.IntegrityError on duplicate/invalid booking."""
    with db:
        fare = db.execute(
            """SELECT q.fare FROM v_fare_quote q JOIN train_run r ON r.train_id = q.train_id
               JOIN seat s ON s.class_code = q.class_code
               WHERE r.run_id=? AND s.seat_id=? AND q.from_seq=? AND q.to_seq=?""",
            (run_id, seat_id, from_seq, to_seq)).fetchone()
        if fare is None:
            raise ValueError("No fare for this segment/seat")
        cur = db.execute(
            "INSERT INTO booking (passenger_id, run_id, seat_id, from_seq, to_seq, fare, booked_at) "
            "VALUES (?,?,?,?,?,?, COALESCE(?, datetime('now')))",
            (passenger_id, run_id, seat_id, from_seq, to_seq, fare["fare"], when))
        db.execute("INSERT INTO payment (pnr, amount, mode) VALUES (?,?,?)",
                   (cur.lastrowid, fare["fare"], mode))
        return cur.lastrowid


def cancel(db, pnr, when):
    """Cancel a ticket; trigger records the refund. `when` = 'YYYY-MM-DD HH:MM'."""
    with db:
        db.execute("UPDATE booking SET status='CANCELLED', cancelled_at=? WHERE pnr=?", (when, pnr))
    return db.execute("SELECT * FROM cancellation WHERE pnr=?", (pnr,)).fetchone()
