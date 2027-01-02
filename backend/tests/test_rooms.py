"""Rooms, availability and the floor WebSocket (AIT-25). Runs on SQLite like test_auth."""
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
from sqlalchemy import delete  # noqa: E402
from starlette.websockets import WebSocketDisconnect  # noqa: E402

from app.main import app  # noqa: E402
from app.db import SessionLocal  # noqa: E402
from app.models import (  # noqa: E402
    Building, ClassSession, Floor, LoginSession, Reservation, Room, User, Verification,
)
from app.realtime import FloorHub  # noqa: E402

NOW = datetime.now(timezone.utc)
SLOT = NOW.replace(minute=0, second=0, microsecond=0) + timedelta(hours=3)  # inside the 1-72 h window
LATER = SLOT + timedelta(hours=1)
FAR = SLOT + timedelta(hours=100)  # outside the window


def iso(value: datetime) -> str:
    return value.isoformat()


class RoomsApiTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)
        self.client.__enter__()
        asyncio.run(self.fill())
        self.token = self.login("240078@astanait.edu.kz")
        self.other = self.login("240079@astanait.edu.kz")
        asyncio.run(self.book())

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
            self.floor_id = floor.id
            db.add_all([
                Room(floor_id=floor.id, code="C1.2.233L", section="C1.2", number="233L"),
                Room(floor_id=floor.id, code="C1.2.237L", section="C1.2", number="237L"),
                Room(floor_id=floor.id, code="C1.2.240", section="C1.2", number="240"),
                Room(floor_id=floor.id, code="C1.2.254", section="C1.2", number="254", bookable=False),
                Room(floor_id=floor.id, code="C1.2.299", section="C1.2", number="299", active=False),
                Room(floor_id=floor.id, code="C1.3.235L", section="C1.3", number="235L"),
            ])
            await db.commit()

    async def book(self):
        async with SessionLocal() as db:
            rooms = {r.code: r.id for r in (await db.execute(Room.__table__.select())).all()}
            users = {u.email: u.id for u in (await db.execute(User.__table__.select())).all()}
            db.add_all([
                # 237L has a class in SLOT
                ClassSession(room_id=rooms["C1.2.237L"], title="Algorithms", start_at=SLOT, end_at=SLOT + timedelta(minutes=90)),
                # 233L booked by me in SLOT, 240 booked by someone else in SLOT
                Reservation(room_id=rooms["C1.2.233L"], user_id=users["240078@astanait.edu.kz"], start_at=SLOT, end_at=LATER),
                Reservation(room_id=rooms["C1.2.240"], user_id=users["240079@astanait.edu.kz"], start_at=SLOT, end_at=LATER),
                # a cancelled booking must not count
                Reservation(room_id=rooms["C1.3.235L"], user_id=users["240079@astanait.edu.kz"], start_at=SLOT, end_at=LATER,
                            status="cancelled"),
            ])
            await db.commit()

    def login(self, email: str) -> str:
        self.client.post("/auth/register", json={"name": "Student", "email": email, "password": "Password123"})
        response = self.client.post("/auth/verify-email", json={"email": email, "code": "123456"})
        return response.json()["access_token"]

    def get(self, url: str, token: str | None = None, **params):
        headers = {"Authorization": f"Bearer {token or self.token}"}
        return self.client.get(url, headers=headers, params=params)

    def test_login_required(self):
        self.assertEqual(self.client.get("/buildings").status_code, 401)
        self.assertEqual(self.client.get("/rooms/availability", params={"start": iso(SLOT), "room": "C1.2.233L"}).status_code, 401)

    def test_buildings_list_floors_with_counts(self):
        data = self.get("/buildings").json()
        self.assertEqual(data[0]["code"], "C1")
        self.assertEqual(data[0]["floors"], [{"id": self.floor_id, "number": 2, "rooms": 5, "bookable_rooms": 4}])

    def test_floor_rooms_without_slot(self):
        rooms = self.get("/buildings/C1/floors/2/rooms").json()
        self.assertEqual([r["code"] for r in rooms], ["C1.2.233L", "C1.2.237L", "C1.2.240", "C1.2.254", "C1.3.235L"])
        self.assertIsNone(rooms[0]["availability"])
        only = self.get("/buildings/C1/floors/2/rooms", section="C1.3").json()
        self.assertEqual([r["code"] for r in only], ["C1.3.235L"])

    def test_floor_rooms_for_a_slot(self):
        rooms = {r["code"]: r["availability"] for r in self.get("/buildings/C1/floors/2/rooms", start=iso(SLOT)).json()}
        self.assertEqual(rooms["C1.2.233L"], {"status": "occupied", "reason": None, "mine": True})
        self.assertEqual(rooms["C1.2.237L"], {"status": "occupied", "reason": "Занятие", "mine": False})
        self.assertEqual(rooms["C1.2.240"], {"status": "occupied", "reason": None, "mine": False})
        self.assertEqual(rooms["C1.2.254"]["status"], "unavailable")
        self.assertEqual(rooms["C1.3.235L"], {"status": "free", "reason": None, "mine": False})

    def test_mine_depends_on_who_asks(self):
        data = self.get("/rooms/availability", token=self.other, start=iso(SLOT), room=["C1.2.233L", "C1.2.240"]).json()
        self.assertFalse(data["rooms"]["C1.2.233L"]["mine"])
        self.assertTrue(data["rooms"]["C1.2.240"]["mine"])

    def test_availability_by_codes(self):
        local = SLOT.astimezone(timezone(timedelta(hours=5)))  # Astana time gives the same slot
        data = self.get("/rooms/availability", start=iso(local), room=["C1.2.233L", "C1.3.235L", "C9.9.999"]).json()
        self.assertEqual(data["start"][:13], SLOT.isoformat()[:13])
        self.assertEqual(data["rooms"]["C1.2.233L"]["status"], "occupied")
        self.assertEqual(data["rooms"]["C1.3.235L"]["status"], "free")
        self.assertEqual(data["rooms"]["C9.9.999"]["status"], "unavailable")

    def test_next_slot_is_free(self):
        data = self.get("/rooms/availability", start=iso(LATER), room=["C1.2.233L", "C1.2.240"]).json()
        self.assertEqual({code: a["status"] for code, a in data["rooms"].items()}, {"C1.2.233L": "free", "C1.2.240": "free"})

    def test_outside_booking_window(self):
        data = self.get("/rooms/availability", start=iso(FAR), room=["C1.3.235L"]).json()
        self.assertEqual(data["rooms"]["C1.3.235L"]["status"], "unavailable")
        self.assertIn("1-72", data["rooms"]["C1.3.235L"]["reason"])

    def test_bad_slot_start(self):
        self.assertEqual(self.get("/rooms/availability", start=iso(SLOT + timedelta(minutes=30)), room="C1.2.233L").status_code, 422)
        self.assertEqual(self.get("/rooms/availability", start="2027-01-05T14:00:00", room="C1.2.233L").status_code, 422)
        self.assertEqual(self.get("/rooms/availability", start=iso(SLOT)).status_code, 422)  # no room

    def test_not_found(self):
        self.assertEqual(self.get("/buildings/C1/floors/9/rooms").status_code, 404)
        self.assertEqual(self.get("/rooms/C9.9.999").status_code, 404)
        self.assertEqual(self.get("/rooms/C1.2.233L").json()["floor"], 2)

    def test_websocket_needs_token(self):
        with self.assertRaises(WebSocketDisconnect) as caught:
            with self.client.websocket_connect("/ws/buildings/C1/floors/2") as socket:
                socket.receive_text()
        self.assertEqual(caught.exception.code, 4401)

    def test_websocket_subscribe_and_ping(self):
        with self.client.websocket_connect(f"/ws/buildings/C1/floors/2?token={self.token}") as socket:
            self.assertEqual(socket.receive_json(), {"type": "subscribed", "building": "C1", "floor": 2})
            socket.send_text("ping")
            self.assertEqual(socket.receive_text(), "pong")
        with self.assertRaises(WebSocketDisconnect) as caught:
            with self.client.websocket_connect(f"/ws/buildings/C1/floors/9?token={self.token}") as socket:
                socket.receive_text()
        self.assertEqual(caught.exception.code, 4404)


class FakeSocket:
    def __init__(self, fail: bool = False):
        self.sent: list[str] = []
        self.fail = fail

    async def send_text(self, text: str) -> None:
        if self.fail:
            raise RuntimeError("closed")
        self.sent.append(text)


class FloorHubTests(unittest.TestCase):
    def test_publish_reaches_only_that_floor_and_drops_dead_sockets(self):
        hub = FloorHub()
        a, b, dead, other_floor = FakeSocket(), FakeSocket(), FakeSocket(fail=True), FakeSocket()
        for socket in (a, b, dead):
            hub.subscribe(1, socket)
        hub.subscribe(2, other_floor)

        delivered = asyncio.run(hub.publish(1, {"type": "room.updated", "room": "C1.2.233L", "status": "occupied"}))

        self.assertEqual(delivered, 2)
        self.assertIn('"room": "C1.2.233L"', a.sent[0])
        self.assertEqual(len(b.sent), 1)
        self.assertEqual(other_floor.sent, [])
        self.assertEqual(hub.count(1), 2)  # the dead one is gone
        hub.unsubscribe(1, a)
        hub.unsubscribe(1, b)
        self.assertEqual(hub.count(1), 0)


if __name__ == "__main__":
    unittest.main()
