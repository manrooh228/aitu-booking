"""N students try to book the same room and slot at the same moment.

Needs the running API in development mode (code 123456):
    docker compose up -d && docker compose exec api python -m app.seed
    python backend/scripts/race_check.py --students 50
Expected: exactly one 201, all others 409.
"""
from __future__ import annotations

import argparse
import asyncio
import collections
import datetime as dt
import time

import httpx


async def token(client: httpx.AsyncClient, number: int, run: str) -> str:
    email = f"race{run}{number:03d}@astanait.edu.kz"
    await client.post("/auth/register", json={"name": f"Race {number}", "email": email, "password": "Password123"})
    response = await client.post("/auth/verify-email", json={"email": email, "code": "123456"})
    return response.json()["access_token"]


async def main(api: str, students: int, room: str) -> None:
    run = dt.datetime.now().strftime("%H%M%S")
    async with httpx.AsyncClient(base_url=api, timeout=30) as client:
        tokens = [await token(client, i, run) for i in range(students)]
        start = (dt.datetime.now(dt.timezone.utc).replace(minute=0, second=0, microsecond=0)
                 + dt.timedelta(hours=3)).isoformat()

        async def attempt(value: str) -> int:
            response = await client.post("/reservations", json={"room": room, "start": start},
                                         headers={"Authorization": f"Bearer {value}"})
            return response.status_code

        began = time.perf_counter()
        codes = await asyncio.gather(*(attempt(value) for value in tokens))
        took = time.perf_counter() - began
    print(f"{students} parallel bookings of {room} at {start}: {dict(collections.Counter(codes))} in {took:.2f} s")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--api", default="http://127.0.0.1:8001")
    parser.add_argument("--students", type=int, default=50)
    parser.add_argument("--room", default="C1.2.233L")
    args = parser.parse_args()
    asyncio.run(main(args.api, args.students, args.room))
