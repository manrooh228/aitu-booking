"""Buildings, floors, rooms and room availability for one slot (AIT-25)."""
from __future__ import annotations

from datetime import datetime
from enum import Enum
from typing import Annotated

from fastapi import APIRouter, HTTPException, Query, WebSocket, WebSocketDisconnect
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from .auth import CurrentUser, session_for_token
from .db import Db, SessionLocal, utcnow
from .models import Building, ClassSession, Floor, Reservation, ReservationStatus, Room
from .realtime import hub
from .rules import SlotError, in_booking_window, slot_bounds

router = APIRouter(tags=["rooms"])

NOT_BOOKABLE = "Аудитория не для бронирования"
OUTSIDE_WINDOW = "Бронировать можно за 1-72 часа до начала"
CLASS = "Занятие"


class RoomStatus(str, Enum):
    free = "free"
    occupied = "occupied"
    unavailable = "unavailable"


class FloorOut(BaseModel):
    id: int
    number: int
    rooms: int
    bookable_rooms: int


class BuildingOut(BaseModel):
    code: str
    name: str
    floors: list[FloorOut]


class RoomOut(BaseModel):
    code: str
    section: str
    number: str
    floor: int
    floor_id: int
    kind: str
    capacity: int | None
    bookable: bool


class Availability(BaseModel):
    """Same fields as RoomAvailability in the mobile app."""

    status: RoomStatus
    reason: str | None = None
    mine: bool = False


class RoomWithStatus(RoomOut):
    availability: Availability | None = None  # only when ?start= is given


class SlotAvailability(BaseModel):
    start: datetime
    end: datetime
    rooms: dict[str, Availability]


def room_out(room: Room, floor: Floor) -> RoomOut:
    return RoomOut(
        code=room.code, section=room.section, number=room.number, floor=floor.number,
        floor_id=floor.id, kind=room.kind, capacity=room.capacity, bookable=room.bookable,
    )


def parse_slot(start: datetime) -> tuple[datetime, datetime]:
    try:
        return slot_bounds(start)
    except SlotError as error:
        raise HTTPException(422, str(error)) from error


async def availability_for(
    db: AsyncSession, rooms: list[Room], start: datetime, end: datetime, user_id: int, now: datetime,
) -> dict[str, Availability]:
    """Status of each room for [start, end). Two queries for any number of rooms."""
    ids = [room.id for room in rooms]
    classes = set((await db.scalars(
        select(ClassSession.room_id).where(
            ClassSession.room_id.in_(ids), ClassSession.start_at < end, ClassSession.end_at > start,
        )
    )).all())
    booked: dict[int, int] = {
        room_id: owner for room_id, owner in (await db.execute(
            select(Reservation.room_id, Reservation.user_id).where(
                Reservation.room_id.in_(ids),
                Reservation.status == ReservationStatus.confirmed,
                Reservation.start_at < end,
                Reservation.end_at > start,
            )
        )).all()
    }
    window_open = in_booking_window(start, now)
    result: dict[str, Availability] = {}
    for room in rooms:
        if room.id in booked:
            # Shown even outside the window, so the student sees their own booking.
            result[room.code] = Availability(status=RoomStatus.occupied, mine=booked[room.id] == user_id)
        elif room.id in classes:
            result[room.code] = Availability(status=RoomStatus.occupied, reason=CLASS)
        elif not room.active or not room.bookable:
            result[room.code] = Availability(status=RoomStatus.unavailable, reason=NOT_BOOKABLE)
        elif not window_open:
            result[room.code] = Availability(status=RoomStatus.unavailable, reason=OUTSIDE_WINDOW)
        else:
            result[room.code] = Availability(status=RoomStatus.free)
    return result


async def get_floor(db: AsyncSession, building: str, number: int) -> Floor:
    floor = await db.scalar(
        select(Floor).join(Building).where(Building.code == building, Floor.number == number)
    )
    if floor is None:
        raise HTTPException(404, "Этаж не найден")
    return floor


@router.get("/buildings", response_model=list[BuildingOut])
async def buildings(db: Db, current: CurrentUser) -> list[BuildingOut]:
    result = []
    for building in (await db.scalars(select(Building).order_by(Building.code))).all():
        floors = (await db.scalars(select(Floor).where(Floor.building_id == building.id).order_by(Floor.number))).all()
        floor_out = []
        for floor in floors:
            rooms = (await db.scalars(select(Room).where(Room.floor_id == floor.id, Room.active))).all()
            floor_out.append(FloorOut(
                id=floor.id, number=floor.number, rooms=len(rooms), bookable_rooms=sum(r.bookable for r in rooms),
            ))
        result.append(BuildingOut(code=building.code, name=building.name, floors=floor_out))
    return result


@router.get("/buildings/{building}/floors/{number}/rooms", response_model=list[RoomWithStatus])
async def floor_rooms(
    building: str, number: int, db: Db, current: CurrentUser,
    start: Annotated[datetime | None, Query(description="Начало слота, например 2027-01-05T14:00:00+05:00")] = None,
    section: Annotated[str | None, Query(description="Только одна секция, например C1.2")] = None,
):
    """Rooms of one floor. With `start` every room also has its status for that one-hour slot."""
    floor = await get_floor(db, building, number)
    query = select(Room).where(Room.floor_id == floor.id, Room.active).order_by(Room.section, Room.number)
    if section:
        query = query.where(Room.section == section)
    rooms = list((await db.scalars(query)).all())
    if start is None:
        return [RoomWithStatus(**room_out(room, floor).model_dump()) for room in rooms]
    slot_start, slot_end = parse_slot(start)
    states = await availability_for(db, rooms, slot_start, slot_end, current[0].id, utcnow())
    return [RoomWithStatus(**room_out(room, floor).model_dump(), availability=states[room.code]) for room in rooms]


@router.get("/rooms/availability", response_model=SlotAvailability)
async def rooms_availability(
    db: Db, current: CurrentUser,
    start: Annotated[datetime, Query(description="Начало слота, например 2027-01-05T14:00:00+05:00")],
    room: Annotated[list[str], Query(description="Коды аудиторий, например C1.2.233L. Можно несколько.")],
) -> SlotAvailability:
    """Status of the given rooms for one slot: the call behind availability() in the mobile app."""
    if len(room) > 300:
        raise HTTPException(422, "Не больше 300 аудиторий за запрос")
    slot_start, slot_end = parse_slot(start)
    found = list((await db.scalars(select(Room).where(Room.code.in_(room)))).all())
    states = await availability_for(db, found, slot_start, slot_end, current[0].id, utcnow())
    for code in room:
        # Unknown codes are answered too, so the app can ask for every room on its map.
        states.setdefault(code, Availability(status=RoomStatus.unavailable, reason=NOT_BOOKABLE))
    return SlotAvailability(start=slot_start, end=slot_end, rooms=states)


@router.get("/rooms/{code}", response_model=RoomOut)
async def room_detail(code: str, db: Db, current: CurrentUser) -> RoomOut:
    room = await db.scalar(select(Room).where(Room.code == code))
    if room is None:
        raise HTTPException(404, "Аудитория не найдена")
    floor = await db.get(Floor, room.floor_id)
    return room_out(room, floor)


@router.websocket("/ws/buildings/{building}/floors/{number}")
async def floor_updates(socket: WebSocket, building: str, number: int, token: str = "") -> None:
    """Live events of one floor. The token goes in the query (?token=...), WebSocket clients cannot always set headers.

    Events: {"type": "room.updated", "room": "C1.2.233L", "start": ..., "end": ..., "status": "occupied" | "free"}.
    On any event or after a reconnect the client reloads the slot by REST.
    """
    async with SessionLocal() as db:
        current = await session_for_token(db, token)
        floor = await db.scalar(
            select(Floor).join(Building).where(Building.code == building, Floor.number == number)
        )
    # Accept first, so the client gets our close code and not a plain HTTP 403.
    await socket.accept()
    if current is None:
        await socket.close(code=4401, reason="auth required")
        return
    if floor is None:
        await socket.close(code=4404, reason="floor not found")
        return

    hub.subscribe(floor.id, socket)
    try:
        await socket.send_json({"type": "subscribed", "building": building, "floor": number})
        while True:
            # The client may send "ping"; anything else is ignored.
            if await socket.receive_text() == "ping":
                await socket.send_text("pong")
    except WebSocketDisconnect:
        pass
    finally:
        hub.unsubscribe(floor.id, socket)
