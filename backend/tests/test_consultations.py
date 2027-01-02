"""Teacher slots and student consultation bookings (AIT-30, AIT-31). Runs on SQLite like test_auth."""
import asyncio
import contextlib
import io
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
from sqlalchemy import delete, update  # noqa: E402

from app.db import SessionLocal  # noqa: E402
from app.main import app  # noqa: E402
from app.manage import link, set_role  # noqa: E402
from app.models import (  # noqa: E402
    ConsultationBooking, ConsultationSlot, LoginSession, StudentTeacher, TeacherProfile, User, Verification,
)

NOW = datetime.now(timezone.utc)
TOMORROW = (NOW + timedelta(days=1)).replace(hour=9, minute=0, second=0, microsecond=0)
STUDENT = "240078@astanait.edu.kz"
STUDENT2 = "240079@astanait.edu.kz"
TEACHER = "teacher.one@astanait.edu.kz"
TEACHER2 = "teacher.two@astanait.edu.kz"


def quiet(coro):
    """Run a manage command without its console output."""
    with contextlib.redirect_stdout(io.StringIO()):
        return asyncio.run(coro)


def parse(value: str) -> datetime:
    return datetime.fromisoformat(value.replace("Z", "+00:00"))  # Python 3.10 does not read "Z"


class ConsultationTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)
        self.client.__enter__()
        asyncio.run(self.clear())
        self.student = self.login(STUDENT, "Student One")
        self.student2 = self.login(STUDENT2, "Student Two")
        self.teacher = self.login(TEACHER, "Aliya Teacher")
        self.teacher2 = self.login(TEACHER2, "Daniyar Teacher")
        quiet(set_role(TEACHER, "teacher", "Software Engineering", "C1.3.345"))
        quiet(set_role(TEACHER2, "teacher", "Algorithms", None))

    def tearDown(self):
        self.client.__exit__(None, None, None)

    async def clear(self):
        async with SessionLocal() as db:
            for table in (ConsultationBooking, ConsultationSlot, StudentTeacher, TeacherProfile,
                          Verification, LoginSession, User):
                await db.execute(delete(table))
            await db.commit()

    def login(self, email: str, name: str) -> str:
        self.client.post("/auth/register", json={"name": name, "email": email, "password": "Password123"})
        return self.client.post("/auth/verify-email", json={"email": email, "code": "123456"}).json()["access_token"]

    def h(self, token: str) -> dict:
        return {"Authorization": f"Bearer {token}"}

    def me(self, token: str) -> dict:
        return self.client.get("/auth/me", headers=self.h(token)).json()

    def teachers(self, token=None, **params) -> list:
        return self.client.get("/teachers", headers=self.h(token or self.student), params=params).json()

    def publish(self, start=TOMORROW, minutes=20, repeat=1, token=None):
        return self.client.post("/consultations/slots", headers=self.h(token or self.teacher),
                                json={"start": start.isoformat(), "minutes": minutes, "repeat": repeat, "location": "C1.3.345"})

    def book(self, slot_id: int, token=None):
        return self.client.post("/consultations/bookings", json={"slot": slot_id}, headers=self.h(token or self.student))

    def code(self, response) -> str:
        return response.json()["detail"]["code"]

    # ---------- AIT-30 ----------

    def test_teacher_list(self):
        data = self.teachers()
        self.assertEqual([(t["name"], t["department"]) for t in data],
                         [("Aliya Teacher", "Software Engineering"), ("Daniyar Teacher", "Algorithms")])
        self.assertEqual(data[0]["office"], "C1.3.345")
        self.assertFalse(any(t["mine"] for t in data))
        self.assertEqual(self.client.get("/teachers").status_code, 401)

    def test_my_teachers_by_link_or_visit(self):
        quiet(link(STUDENT, TEACHER2))
        self.assertEqual([t["name"] for t in self.teachers(mine="true")], ["Daniyar Teacher"])
        slot = self.publish().json()[0]
        self.book(slot["id"])
        self.assertEqual([t["name"] for t in self.teachers(mine="true")], ["Aliya Teacher", "Daniyar Teacher"])
        self.assertEqual(self.teachers(token=self.student2, mine="true"), [])

    def test_teacher_publishes_slots_in_a_row(self):
        response = self.publish(minutes=20, repeat=3)
        self.assertEqual(response.status_code, 201, response.text)
        slots = response.json()
        self.assertEqual([parse(s["start"]) for s in slots],
                         [TOMORROW, TOMORROW + timedelta(minutes=20), TOMORROW + timedelta(minutes=40)])
        self.assertEqual({s["minutes"] for s in slots}, {20})
        teacher_id = slots[0]["teacher"]
        seen = self.client.get(f"/teachers/{teacher_id}/slots", headers=self.h(self.student)).json()
        self.assertEqual([(s["id"], s["occupied"]) for s in seen], [(s["id"], False) for s in slots])

    def test_slot_rules(self):
        self.assertEqual(self.publish().status_code, 201)
        overlap = self.publish(start=TOMORROW + timedelta(minutes=10))
        self.assertEqual((overlap.status_code, self.code(overlap)), (409, "slot_overlap"))
        self.assertEqual(self.publish(start=TOMORROW + timedelta(minutes=20)).status_code, 201)  # right after is fine
        self.assertEqual(self.publish(token=self.teacher2).status_code, 201)  # other teacher, same time
        self.assertEqual(self.code(self.publish(start=NOW - timedelta(hours=1))), "outside_window")
        self.assertEqual(self.code(self.publish(start=NOW + timedelta(days=40))), "outside_window")
        self.assertEqual(self.publish(minutes=3).status_code, 422)
        self.assertEqual(self.publish(token=self.student).status_code, 403)  # students cannot publish

    def test_unknown_teacher(self):
        self.assertEqual(self.client.get("/teachers/999999/slots", headers=self.h(self.student)).status_code, 404)

    # ---------- AIT-31 ----------

    def test_student_books_and_sees_history(self):
        slot = self.publish().json()[0]
        response = self.book(slot["id"])
        self.assertEqual(response.status_code, 201, response.text)
        booking = response.json()
        self.assertEqual((booking["status"], booking["slot"]["occupied"], booking["teacher"]["name"]),
                         ("confirmed", True, "Aliya Teacher"))
        self.assertTrue(booking["teacher"]["mine"])
        history = self.client.get("/consultations/bookings/me", headers=self.h(self.student)).json()
        self.assertEqual([b["id"] for b in history], [booking["id"]])
        seen = self.client.get(f"/teachers/{slot['teacher']}/slots", headers=self.h(self.student2)).json()
        self.assertTrue(seen[0]["occupied"])

    def test_one_student_per_slot(self):
        slot = self.publish().json()[0]
        self.assertEqual(self.book(slot["id"]).status_code, 201)
        second = self.book(slot["id"], token=self.student2)
        self.assertEqual((second.status_code, self.code(second)), (409, "slot_taken"))

    def test_teacher_sees_who_booked(self):
        slots = self.publish(repeat=2).json()
        self.book(slots[0]["id"])
        mine = self.client.get("/consultations/slots/mine", headers=self.h(self.teacher)).json()
        self.assertEqual(mine[0]["student"], {"name": "Student One", "email": STUDENT})
        self.assertIsNone(mine[1]["student"])
        self.assertEqual(self.client.get("/consultations/slots/mine", headers=self.h(self.student)).status_code, 403)

    def test_student_cancels_and_slot_is_free_again(self):
        slot = self.publish().json()[0]
        booking = self.book(slot["id"]).json()
        self.assertEqual(self.client.delete(f"/consultations/bookings/{booking['id']}", headers=self.h(self.student)).status_code, 204)
        self.assertEqual(self.client.delete(f"/consultations/bookings/{booking['id']}", headers=self.h(self.student)).status_code, 204)
        self.assertEqual(self.book(slot["id"], token=self.student2).status_code, 201)
        history = self.client.get("/consultations/bookings/me", headers=self.h(self.student)).json()
        self.assertEqual([b["status"] for b in history], ["cancelled"])

    def test_only_own_booking_can_be_cancelled(self):
        slot = self.publish().json()[0]
        booking = self.book(slot["id"]).json()
        response = self.client.delete(f"/consultations/bookings/{booking['id']}", headers=self.h(self.student2))
        self.assertEqual((response.status_code, self.code(response)), (404, "booking_not_found"))

    def test_teacher_cancels_slot_and_booking_goes_with_it(self):
        slot = self.publish().json()[0]
        self.book(slot["id"])
        self.assertEqual(self.client.delete(f"/consultations/slots/{slot['id']}", headers=self.h(self.teacher)).status_code, 204)
        self.assertEqual(self.client.get(f"/teachers/{slot['teacher']}/slots", headers=self.h(self.student)).json(), [])
        history = self.client.get("/consultations/bookings/me", headers=self.h(self.student)).json()
        self.assertEqual(history[0]["status"], "cancelled")
        other = self.client.delete(f"/consultations/slots/{slot['id']}", headers=self.h(self.teacher2))
        self.assertEqual(other.status_code, 404)
        self.assertEqual(self.book(slot["id"], token=self.student2).status_code, 404)

    def test_started_slot(self):
        slot = self.publish().json()[0]
        booking = self.book(slot["id"]).json()
        past = NOW - timedelta(minutes=5)

        async def move():
            async with SessionLocal() as db:
                await db.execute(update(ConsultationSlot).where(ConsultationSlot.id == slot["id"])
                                 .values(start_at=past, end_at=past + timedelta(minutes=20)))
                await db.commit()
        asyncio.run(move())
        cancel = self.client.delete(f"/consultations/bookings/{booking['id']}", headers=self.h(self.student))
        self.assertEqual((cancel.status_code, self.code(cancel)), (409, "already_started"))
        late = self.publish(start=TOMORROW + timedelta(hours=2)).json()[0]
        asyncio.run(self._move_to(late["id"], past - timedelta(hours=1)))
        self.assertEqual(self.code(self.book(late["id"], token=self.student2)), "slot_started")

    async def _move_to(self, slot_id: int, start: datetime):
        async with SessionLocal() as db:
            await db.execute(update(ConsultationSlot).where(ConsultationSlot.id == slot_id)
                             .values(start_at=start, end_at=start + timedelta(minutes=20)))
            await db.commit()

    def test_teachers_cannot_book(self):
        slot = self.publish().json()[0]
        response = self.book(slot["id"], token=self.teacher2)
        self.assertEqual((response.status_code, self.code(response)), (403, "students_only"))


if __name__ == "__main__":
    unittest.main()
