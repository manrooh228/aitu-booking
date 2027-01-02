"""Fill the campus tables: building C1 (EXPO), floors 1-3 and their rooms.

Safe to run many times: existing rooms are updated, nothing is deleted.
    docker compose exec api python -m app.seed
"""
from __future__ import annotations

import asyncio
import json
from pathlib import Path

from sqlalchemy import select

from .db import SessionLocal, engine
from .models import Building, Floor, Room

ROOMS_FILE = Path(__file__).with_name("seed_data") / "c1_rooms.json"


async def seed() -> dict[str, int]:
    rooms = json.loads(ROOMS_FILE.read_text(encoding="utf-8"))
    async with SessionLocal() as db:
        building = await db.scalar(select(Building).where(Building.code == "C1"))
        if building is None:
            building = Building(code="C1", name="EXPO, блок C1")
            db.add(building)
            await db.flush()

        floors: dict[int, Floor] = {}
        for number in sorted({room["floor"] for room in rooms}):
            floor = await db.scalar(select(Floor).where(Floor.building_id == building.id, Floor.number == number))
            if floor is None:
                floor = Floor(building_id=building.id, number=number)
                db.add(floor)
                await db.flush()
            floors[number] = floor

        existing = {room.code: room for room in (await db.scalars(select(Room))).all()}
        created = 0
        for item in rooms:
            room = existing.get(item["code"])
            if room is None:
                room = Room(code=item["code"])
                db.add(room)
                created += 1
            room.floor_id = floors[item["floor"]].id
            room.section = item["section"]
            room.number = item["number"]
            room.bookable = item["bookable"]
        await db.commit()
    return {"rooms": len(rooms), "created": created, "bookable": sum(r["bookable"] for r in rooms)}


async def main() -> None:
    result = await seed()
    await engine.dispose()
    print(f"C1: {result['rooms']} rooms ({result['created']} new), {result['bookable']} bookable by students")


if __name__ == "__main__":
    asyncio.run(main())
