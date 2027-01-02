"""Create, list and cancel bookings (AIT-26). Runs on SQLite like test_auth.

The race between parallel requests is checked on PostgreSQL in test_schema_postgres
(the database constraint) and by hand against the running API (see README).
"""
import asyncio
import os
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

_db = tempfile.TemporaryDirectory()
os.environ.setdefault("DATABASE_URL", f"sqlite+aiosqlite:///{Path(_db.name) / 'test.db'}")
os.environ.setdefault("ENVIRONMENT", "development")
os.environ.setdefault("AUTH_DEV_CODE", "1")

from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import delete, select, update  # noqa: E402

from app.db import SessionLocal  # noqa: E402
from app.main import app  # noqa: E402
from app.models import (  # noqa: E402
    Building, ClassSession, Floor, LoginSession, Reservation, Role, Room, User, Verification,
)

NOW = datetime.now(timezone.utc)
SLOT = NOW.replace(minute=0, second=0, microsecond=0) + timedelta(hours=3)
ME = "240078@astanait.edu.kz"
OTHER = "240079@astanait.edu.kz"
ADMIN = "admin.test@astanait.edu.kz"


def parse(value: str) -> datetime:
    return datetime.fromisoformat(value.replace("Z", "+00:00"))  # Python 3.10 does not read "Z"


class BookingTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)
        self.client.__enter__()
        asyncio.run(self.fill())
        self.me = self.login(ME)
        self.other = self.login(OTHER)
        self.admin = self.login(ADMIN)
        asyncio.run(self.run_sql(update(User).where(User.email == ADMIN).values(role=Role.admin)))

    def tearDown(self):
        self.client.__exit__(None, None, None)

    async def fill(self):
        async with SessionLocal() as db:
            for table in (Reservation, ClassSession, Room, Floor, Building, Verification, LoginSession, User):
                await db.execute(delete(table))
            building = Building(code="C1", name="EXPO, блок C1")
            db.add(building)
            await db.flush()
            floor = Floor(building_id=building.id, number=2)
            db.add(floor)
            await db.flush()
            rooms = [
                Room(floor_id=floor.id, code="C1.2.233L", section="C1.2", number="233L"),
                Room(floor_id=floor.id, code="C1.2.237L", section="C1.2", number="237L"),
                Room(floor_id=floor.id, code="C1.2.240", section="C1.2", number="240"),
                Room(floor_id=floor.id, code="C1.2.254", section="C1.2", number="254", bookable=False),
            ]
            db.add_all(rooms)
            await db.flush()
            db.add(ClassSession(room_id=rooms[1].id, title="Algorithms", start_at=SLOT, end_at=SLOT + timedelta(minutes=90)))
            await db.commit()

    async def run_sql(self, statement):
        async with SessionLocal() as db:
            result = await db.execute(statement)
            await db.commit()
            return result

    def login(self, email: str) -> str:
        self.client.post("/auth/register", json={"name": "Student", "email": email, "password": "Password123"})
        return self.client.post("/auth/verify-email", json={"email": email, "code": "123456"}).json()["access_token"]

    def auth(self, token: str) -> dict:
        return {"Authorization": f"Bearer {token}"}

    def book(self, room="C1.2.233L", start=SLOT, token=None):
        return self.client.post("/reservations", json={"room": room, "start": start.isoformat()},
                                headers=self.auth(token or self.me))

    def code(self, response) -> str:
        return response.json()["detail"]["code"]

    def test_book_and_list(self):
        response = self.book()
        self.assertEqual(response.status_code, 201)
        booking = response.json()
        self.assertEqual(booking["room"], "C1.2.233L")
        self.assertEqual(parse(booking["end"]) - parse(booking["start"]), timedelta(hours=1))
        self.assertEqual(booking["status"], "confirmed")
        mine = self.client.get("/reservations/me", headers=self.auth(self.me)).json()
        self.assertEqual([b["id"] for b in mine], [booking["id"]])
        self.assertEqual(self.client.get("/reservations/me", headers=self.auth(self.other)).json(), [])

    def test_status_changes_for_everyone(self):
        self.book()
        params = {"start": SLOT.isoformat(), "room": "C1.2.233L"}
        other_view = self.client.get("/rooms/availability", params=params, headers=self.auth(self.other)).json()
        self.assertEqual(other_view["rooms"]["C1.2.233L"], {"status": "occupied", "reason": None, "mine": False})
        my_view = self.client.get("/rooms/availability", params=params, headers=self.auth(self.me)).json()
        self.assertTrue(my_view["rooms"]["C1.2.233L"]["mine"])

    def test_same_slot_twice_is_409(self):
        self.assertEqual(self.book().status_code, 201)
        second = self.book(token=self.other)
        self.assertEqual(second.status_code, 409)
        self.assertEqual(self.code(second), "slot_taken")

    def test_next_slot_and_other_room_are_fine(self):
        self.assertEqual(self.book().status_code, 201)
        self.assertEqual(self.book(start=SLOT + timedelta(hours=1), token=self.other).status_code, 201)
        self.assertEqual(self.book(room="C1.2.240", token=self.other).status_code, 201)

    def test_rules(self):
        cases = [
            (self.book(room="C1.2.237L"), 409, "class_in_room"),
            (self.book(room="C1.2.254"), 422, "not_bookable"),
            (self.book(room="C9.9.999"), 404, "room_not_found"),
            (self.book(start=NOW.replace(minute=0, second=0, microsecond=0)), 422, "outside_window"),  # this hour already started
            (self.book(start=SLOT + timedelta(hours=80)), 422, "outside_window"),
            (self.book(start=SLOT + timedelta(minutes=30)), 422, "bad_slot"),
        ]
        for response, status, code in cases:
            with self.subTest(code=code):
                self.assertEqual(response.status_code, status, response.text)
                self.assertEqual(self.code(response), code)
        no_login = self.client.post("/reservations", json={"room": "C1.2.233L", "start": SLOT.isoformat()})
        self.assertEqual(no_login.status_code, 401)

    def test_limit_of_two_active_bookings(self):
        first = self.book().json()
        self.assertEqual(self.book(start=SLOT + timedelta(hours=1)).status_code, 201)
        third = self.book(start=SLOT + timedelta(hours=2))
        self.assertEqual((third.status_code, self.code(third)), (409, "limit_reached"))
        self.client.delete(f"/reservations/{first['id']}", headers=self.auth(self.me))
        self.assertEqual(self.book(start=SLOT + timedelta(hours=2)).status_code, 201)

    def test_cancel_frees_the_slot(self):
        booking = self.book().json()
        self.assertEqual(self.client.delete(f"/reservations/{booking['id']}", headers=self.auth(self.me)).status_code, 204)
        self.assertEqual(self.client.delete(f"/reservations/{booking['id']}", headers=self.auth(self.me)).status_code, 204)
        self.assertEqual(self.book(token=self.other).status_code, 201)
        history = self.client.get("/reservations/me", params={"scope": "all"}, headers=self.auth(self.me)).json()
        self.assertEqual([b["status"] for b in history], ["cancelled"])
        self.assertEqual(self.client.get("/reservations/me", headers=self.auth(self.me)).json(), [])

    def test_only_owner_or_admin_can_cancel(self):
        booking = self.book().json()
        response = self.client.delete(f"/reservations/{booking['id']}", headers=self.auth(self.other))
        self.assertEqual((response.status_code, self.code(response)), (404, "reservation_not_found"))
        self.assertEqual(self.client.delete(f"/reservations/{booking['id']}", headers=self.auth(self.admin)).status_code, 204)

    def test_started_booking_cannot_be_cancelled(self):
        booking = self.book().json()
        past = NOW - timedelta(minutes=10)
        asyncio.run(self.run_sql(update(Reservation).where(Reservation.id == booking["id"])
                                 .values(start_at=past, end_at=past + timedelta(hours=1))))
        response = self.client.delete(f"/reservations/{booking['id']}", headers=self.auth(self.me))
        self.assertEqual((response.status_code, self.code(response)), (409, "already_started"))

    def test_floor_gets_live_events(self):
        with self.client.websocket_connect(f"/ws/buildings/C1/floors/2?token={self.other}") as socket:
            self.assertEqual(socket.receive_json()["type"], "subscribed")
            booking = self.book().json()
            event = socket.receive_json()
            self.assertEqual((event["type"], event["room"], event["status"]), ("room.updated", "C1.2.233L", "occupied"))
            self.assertEqual(parse(event["start"]), parse(booking["start"]))
            self.client.delete(f"/reservations/{booking['id']}", headers=self.auth(self.me))
            self.assertEqual(socket.receive_json()["status"], "free")

    def test_rejected_booking_sends_no_event(self):
        self.book()
        with self.client.websocket_connect(f"/ws/buildings/C1/floors/2?token={self.other}") as socket:
            socket.receive_json()  # subscribed
            self.assertEqual(self.book(token=self.other).status_code, 409)
            socket.send_text("ping")
            self.assertEqual(socket.receive_text(), "pong")  # nothing came before the pong

    def test_rows_in_db(self):
        self.book()
        self.book(token=self.other)

        async def count():
            async with SessionLocal() as db:
                return len((await db.scalars(select(Reservation))).all())
        self.assertEqual(asyncio.run(count()), 1)


if __name__ == "__main__":
    unittest.main()
