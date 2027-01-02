"""Schema tests on a real PostgreSQL (the overlap rule exists only there).

Run with a throwaway database whose name ends in "_test":
    TEST_DATABASE_URL=postgresql+asyncpg://aitu:PASSWORD@127.0.0.1:5433/aitu_booking_test
The test wipes that database, so it refuses any other name.
"""
import asyncio
import os
import subprocess
import sys
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

from sqlalchemy import text
from sqlalchemy.engine import make_url
from sqlalchemy.exc import DBAPIError, IntegrityError
from sqlalchemy.ext.asyncio import create_async_engine
from sqlalchemy.pool import NullPool

URL = os.environ.get("TEST_DATABASE_URL", "")
BACKEND = Path(__file__).resolve().parents[1]
T0 = datetime(2027, 1, 11, 10, 0, tzinfo=timezone.utc)


def alembic(*args: str) -> subprocess.CompletedProcess:
    env = {**os.environ, "DATABASE_URL": URL, "PYTHONDONTWRITEBYTECODE": "1"}
    return subprocess.run(
        [sys.executable, "-m", "alembic", *args],
        cwd=BACKEND, env=env, capture_output=True, text=True, timeout=120,
    )


def sqlstate(error: DBAPIError) -> str | None:
    orig = error.orig
    return getattr(orig, "sqlstate", None) or getattr(getattr(orig, "__cause__", None), "sqlstate", None)


@unittest.skipUnless(URL, "TEST_DATABASE_URL is not set")
class SchemaTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not make_url(URL).database.endswith("_test"):
            raise RuntimeError("TEST_DATABASE_URL must point to a database whose name ends in _test")

        async def wipe():
            engine = create_async_engine(URL)
            async with engine.begin() as conn:
                await conn.execute(text("DROP SCHEMA public CASCADE"))
                await conn.execute(text("CREATE SCHEMA public"))
            await engine.dispose()

        asyncio.run(wipe())
        result = alembic("upgrade", "head")
        if result.returncode != 0:
            raise RuntimeError(result.stderr)

    def setUp(self):
        self.engine = create_async_engine(URL, poolclass=NullPool)  # each test uses its own event loop
        self.run_async(self.reset())

    def tearDown(self):
        self.run_async(self.engine.dispose())

    def run_async(self, coro):
        return asyncio.run(coro)

    async def reset(self):
        async with self.engine.begin() as conn:
            await conn.execute(text(
                "TRUNCATE consultation_bookings, consultation_slots, reservations, class_sessions, rooms, floors, buildings, auth_users RESTART IDENTITY CASCADE"
            ))
            await conn.execute(text("INSERT INTO buildings (code, name) VALUES ('C1', 'EXPO C1')"))
            await conn.execute(text("INSERT INTO floors (building_id, number) VALUES (1, 2)"))
            await conn.execute(text(
                "INSERT INTO rooms (floor_id, code, section, number) VALUES "
                "(1, 'C1.2.233L', 'C1.2', '233L'), (1, 'C1.2.237L', 'C1.2', '237L')"
            ))
            await conn.execute(text(
                "INSERT INTO auth_users (name, email, password_hash, verified) VALUES "
                "('A', '240001@astanait.edu.kz', 'x', true), ('B', '240002@astanait.edu.kz', 'x', true)"
            ))

    async def book(self, room=1, user=1, start=T0, hours=1.0, status="confirmed"):
        async with self.engine.begin() as conn:
            await conn.execute(
                text("INSERT INTO reservations (room_id, user_id, start_at, end_at, status) VALUES (:r, :u, :s, :e, :st)"),
                {"r": room, "u": user, "s": start, "e": start + timedelta(hours=hours), "st": status},
            )

    def assert_rejected(self, coro, code: str):
        with self.assertRaises(IntegrityError) as caught:
            self.run_async(coro)
        self.assertEqual(sqlstate(caught.exception), code)

    def test_overlap_in_same_room_is_rejected(self):
        self.run_async(self.book())
        self.assert_rejected(self.book(user=2, start=T0 + timedelta(minutes=30)), "23P01")

    def test_adjacent_slot_and_other_room_are_allowed(self):
        self.run_async(self.book())
        self.run_async(self.book(user=2, start=T0 + timedelta(hours=1)))  # [10,11) and [11,12)
        self.run_async(self.book(room=2, user=2))

    def test_cancelled_booking_does_not_block(self):
        self.run_async(self.book(status="cancelled"))
        self.run_async(self.book(user=2))

    def test_bad_values_are_rejected(self):
        self.assert_rejected(self.book(hours=0), "23514")          # end must be after start
        self.assert_rejected(self.book(status="pending"), "23514")  # unknown status

        async def bad_role():
            async with self.engine.begin() as conn:
                await conn.execute(text("UPDATE auth_users SET role = 'root' WHERE id = 1"))
        self.assert_rejected(bad_role(), "23514")

    def test_new_users_are_students(self):
        async def roles():
            async with self.engine.connect() as conn:
                return (await conn.execute(text("SELECT DISTINCT role FROM auth_users"))).scalars().all()
        self.assertEqual(self.run_async(roles()), ["student"])

    def test_parallel_bookings_only_one_wins(self):
        async def attempt():
            try:
                await self.book(user=2)
                return "ok"
            except DBAPIError as error:
                return sqlstate(error)

        async def race():
            return await asyncio.gather(*(attempt() for _ in range(20)))

        results = self.run_async(race())
        # Exactly one booking exists. The losers get 23P01 (overlap), or
        # sometimes 40P01 (deadlock): two exclusion checks can wait on each
        # other and PostgreSQL aborts one. Both mean "slot taken" for the API.
        self.assertEqual(results.count("ok"), 1, results)
        self.assertEqual(results.count("23P01") + results.count("40P01"), 19, results)

        async def count():
            async with self.engine.connect() as conn:
                return (await conn.execute(text("SELECT count(*) FROM reservations"))).scalar()
        self.assertEqual(self.run_async(count()), 1)

    def test_seed_loads_c1_rooms_and_can_run_twice(self):
        async def wipe_campus():
            async with self.engine.begin() as conn:
                await conn.execute(text("TRUNCATE reservations, rooms, floors, buildings RESTART IDENTITY CASCADE"))
        self.run_async(wipe_campus())

        env = {**os.environ, "DATABASE_URL": URL, "PYTHONDONTWRITEBYTECODE": "1"}
        for _ in range(2):
            result = subprocess.run([sys.executable, "-m", "app.seed"], cwd=BACKEND, env=env,
                                    capture_output=True, text=True, timeout=120)
            self.assertEqual(result.returncode, 0, result.stderr)

        async def counts():
            async with self.engine.connect() as conn:
                return (await conn.execute(text(
                    "SELECT (SELECT count(*) FROM buildings), (SELECT count(*) FROM floors), "
                    "count(*), count(*) FILTER (WHERE bookable) FROM rooms"
                ))).one()
        self.assertEqual(tuple(self.run_async(counts())), (1, 3, 258, 118))

    def test_consultation_constraints(self):
        async def slot(start, minutes=20, teacher=1):
            async with self.engine.begin() as conn:
                return (await conn.execute(text(
                    "INSERT INTO consultation_slots (teacher_id, start_at, end_at) VALUES (:t, :s, :e) RETURNING id"
                ), {"t": teacher, "s": start, "e": start + timedelta(minutes=minutes)})).scalar()

        async def take(slot_id, student, state="confirmed"):
            async with self.engine.begin() as conn:
                await conn.execute(text(
                    "INSERT INTO consultation_bookings (slot_id, student_id, status) VALUES (:s, :u, :st)"
                ), {"s": slot_id, "u": student, "st": state})

        first = self.run_async(slot(T0))
        self.assert_rejected(slot(T0 + timedelta(minutes=10)), "23P01")   # same teacher, overlapping
        self.run_async(slot(T0 + timedelta(minutes=20)))                  # right after: fine
        self.run_async(slot(T0, teacher=2))                               # other teacher: fine
        self.run_async(take(first, 1, "cancelled"))
        self.run_async(take(first, 1))
        self.assert_rejected(take(first, 2), "23505")                    # one student per slot

    def test_models_match_migrations(self):
        result = alembic("check")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
