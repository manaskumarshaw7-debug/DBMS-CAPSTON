import sqlite3
import railway as rw

db = rw.connect()


def show(title, rows):
    print(f"\n== {title}")
    for r in rows:
        print("  ", dict(r))


show("Free sleeper seats, run 1 (Delhi->Agra, stops 1-2)", rw.available_seats(db, 1, 1, 2, "SL")[:3])
show("Free sleeper seats, run 1 (Delhi->Bhopal, stops 1-4)", rw.available_seats(db, 1, 1, 4, "SL")[:3])

print("\n== Booking attempts")
try:   # seat 1 is taken Delhi->Jhansi: overlaps
    rw.book(db, 3, 1, 1, 2, 4)
except sqlite3.IntegrityError as e:
    print("   Rejected duplicate seat:", e)
pnr = rw.book(db, 4, 1, 2, 2, 4, "CARD")
print("   Booked PNR", pnr)

print("\n== Cancel PNR", pnr, "30h before departure (25% charge)")
print("  ", dict(rw.cancel(db, pnr, "2026-12-04 00:00")))

for t, v in [("Route-wise occupancy", "v_route_occupancy"), ("Revenue report", "v_revenue_report"),
             ("Passenger report", "v_passenger_report"), ("Tickets", "v_ticket")]:
    show(t, db.execute(f"SELECT * FROM {v}"))
