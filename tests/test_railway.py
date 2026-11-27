import sqlite3, sys, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent.parent))
import railway as rw


class T(unittest.TestCase):
    def setUp(self):
        self.db = rw.connect()

    def test_overlapping_seat_rejected(self):
        with self.assertRaises(sqlite3.IntegrityError):
            rw.book(self.db, 3, 1, 1, 2, 4)           # seat 1 held 1-3

    def test_same_seat_non_overlapping_segment_ok(self):
        rw.book(self.db, 3, 1, 2, 1, 2)
        rw.book(self.db, 4, 1, 2, 2, 3)               # adjacent leg, same seat

    def test_wrong_train_seat_rejected(self):
        with self.assertRaises(sqlite3.IntegrityError):
            rw.book(self.db, 3, 1, 21, 1, 2)          # seat 21 is train 2

    def test_failed_booking_leaves_no_payment(self):
        n = self.db.execute("SELECT COUNT(*) FROM payment").fetchone()[0]
        with self.assertRaises(sqlite3.IntegrityError):
            rw.book(self.db, 3, 1, 1, 2, 4)
        self.assertEqual(n, self.db.execute("SELECT COUNT(*) FROM payment").fetchone()[0])

    def test_availability_excludes_booked(self):
        ids = [r["seat_id"] for r in rw.available_seats(self.db, 1, 1, 2, "SL")]
        self.assertNotIn(1, ids)
        ids = [r["seat_id"] for r in rw.available_seats(self.db, 1, 4, 5, "SL")]
        self.assertNotIn(1, ids)                      # seat 1 held 3-5 overlaps 4-5
        ids = [r["seat_id"] for r in rw.available_seats(self.db, 1, 1, 3, "3A")]
        self.assertNotIn(11, ids)                     # B1-1 held 1-5

    def test_refund_tiers(self):
        for when, charge_pct in [("2026-12-02 00:00", .10), ("2026-12-04 12:00", .25),
                                 ("2026-12-05 00:00", .50), ("2026-12-05 05:00", 1.0)]:
            db = rw.connect()
            fare = db.execute("SELECT fare FROM booking WHERE pnr=1").fetchone()[0]
            c = rw.cancel(db, 1, when)
            self.assertAlmostEqual(c["charge"], round(fare * charge_pct, 2), places=2)
            self.assertAlmostEqual(c["charge"] + c["refund_amount"], fare, places=2)
            self.assertEqual(db.execute("SELECT status FROM payment WHERE pnr=1").fetchone()[0], "REFUNDED")

    def test_cancelled_seat_reusable_and_no_revive(self):
        rw.cancel(self.db, 1, "2026-12-02 00:00")
        rw.book(self.db, 4, 1, 1, 1, 3)
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("UPDATE booking SET status='CONFIRMED' WHERE pnr=1")

    def test_fare_formula(self):
        f = self.db.execute("SELECT fare FROM v_fare_quote WHERE train_id=1 AND from_seq=1 AND to_seq=3 AND class_code='SL'").fetchone()[0]
        self.assertAlmostEqual(f, 403 * 0.60, places=2)


if __name__ == "__main__":
    unittest.main()
