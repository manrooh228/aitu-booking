"""Create, list and cancel room bookings (AIT-26).

Double booking is stopped by the database (constraint no_overlapping_reservations,
migration 0002). The check in Python below only gives a friendly answer in the
usual case; when two requests race, PostgreSQL rejects the second one and we
turn that error into 409.
"""
from __future__ import annotations

from datetime import datetime, timezone
from typing import Annotated

from fastapi import APIRouter, HTTPException, Query, Response, status
from pydantic import BaseModel
from sqlalchemy import func, select
from sqlalchemy.exc import DBAPIError

from .auth import CurrentUser
from .db import Db, utcnow
from .models import ClassSession, Reservation, ReservationStatus, Role, Room, User
from .realtime import hub
from .rules import SlotError, in_booking_window, slot_bounds

router = APIRouter(tags=["reservations"])

MAX_ACTIVE = 2  # FR-11: a student can hold at most 2 upcoming bookings
SLOT_TAKEN_STATES = {"23P01", "40P01"}  # exclusion violation, deadlock between two exclusion checks


class ReservationIn(BaseModel):
    room: str      # room code, e.g. "C1.2.233L"
    start: datetime


class ReservationOut(BaseModel):
    """Same shape as RoomBooking in the mobile app, plus status."""

    id: int
    room: str
    start: datetime
    end: datetime
    status: ReservationStatus


def fail(code: int, reason: str, message: str) -> HTTPException:
    """Errors carry a machine code for the app and a text for the user."""
    return HTTPException(code, {"code": reason, "message": message})


def sqlstate(error: DBAPIError) -> str | None:
    orig = error.orig
    return getattr(orig, "sqlstate", None) or getattr(getattr(orig, "__cause__", None), "sqlstate", None)


def aware(value: datetime) -> datetime:
    """SQLite (unit tests) gives times back without a zone; they are stored in UTC."""
    return value if value.tzinfo else value.replace(tzinfo=timezone.utc)


def out(reservation: Reservation, room_code: str) -> ReservationOut:
    return ReservationOut(
        id=reservation.id, room=room_code, start=aware(reservation.start_at),
        end=aware(reservation.end_at), status=reservation.status,
    )


async def announce(room: Room, reservation: Reservation, state: str) -> None:
    """Tell the floor. Called only after COMMIT."""
    await hub.publish(room.floor_id, {
        "type": "room.updated",
        "room": room.code,
        "start": aware(reservation.start_at).isoformat(),
        "end": aware(reservation.end_at).isoformat(),
        "status": state,
    })


@router.post("/reservations", response_model=ReservationOut, status_code=status.HTTP_201_CREATED)
async def create_reservation(data: ReservationIn, db: Db, current: CurrentUser) -> ReservationOut:
    user = current[0]
    try:
        start, end = slot_bounds(data.start)
    except SlotError as error:
        raise fail(422, "bad_slot", str(error)) from error

    room = await db.scalar(select(Room).where(Room.code == data.room))
    if room is None or not room.active:
        raise fail(404, "room_not_found", "Аудитория не найдена")
    if not room.bookable:
        raise fail(422, "not_bookable", "Эту аудиторию студенты не бронируют")
    now = utcnow()
    if not in_booking_window(start, now):
        raise fail(422, "outside_window", "Бронировать можно за 1-72 часа до начала")

    # Lock my user row: two parallel requests of one student cannot both pass the limit.
    # (PostgreSQL only; SQLite in unit tests ignores FOR UPDATE.)
    await db.execute(select(User.id).where(User.id == user.id).with_for_update())
    active = await db.scalar(select(func.count()).select_from(Reservation).where(
        Reservation.user_id == user.id,
        Reservation.status == ReservationStatus.confirmed,
        Reservation.end_at > now,
    ))
    if active >= MAX_ACTIVE:
        raise fail(409, "limit_reached", f"Можно держать не больше {MAX_ACTIVE} активных броней")

    has_class = await db.scalar(select(ClassSession.id).where(
        ClassSession.room_id == room.id, ClassSession.start_at < end, ClassSession.end_at > start,
    ).limit(1))
    if has_class:
        raise fail(409, "class_in_room", "В это время в аудитории занятие")
    taken = await db.scalar(select(Reservation.id).where(
        Reservation.room_id == room.id,
        Reservation.status == ReservationStatus.confirmed,
        Reservation.start_at < end,
        Reservation.end_at > start,
    ).limit(1))
    if taken:
        raise fail(409, "slot_taken", "Этот слот уже заняли")

    reservation = Reservation(room_id=room.id, user_id=user.id, start_at=start, end_at=end)
    db.add(reservation)
    try:
        await db.commit()
    except DBAPIError as error:
        await db.rollback()
        if sqlstate(error) in SLOT_TAKEN_STATES:
            raise fail(409, "slot_taken", "Этот слот уже заняли") from error
        raise
    await announce(room, reservation, "occupied")
    return out(reservation, room.code)


@router.get("/reservations/me", response_model=list[ReservationOut])
async def my_reservations(
    db: Db, current: CurrentUser,
    scope: Annotated[str, Query(pattern="^(upcoming|all)$")] = "upcoming",
) -> list[ReservationOut]:
    """upcoming: confirmed bookings that have not ended. all: also past and cancelled ones."""
    query = (
        select(Reservation, Room.code).join(Room, Room.id == Reservation.room_id)
        .where(Reservation.user_id == current[0].id).order_by(Reservation.start_at)
    )
    if scope == "upcoming":
        query = query.where(Reservation.status == ReservationStatus.confirmed, Reservation.end_at > utcnow())
    return [out(reservation, code) for reservation, code in (await db.execute(query)).all()]


@router.delete("/reservations/{reservation_id}", status_code=status.HTTP_204_NO_CONTENT)
async def cancel_reservation(reservation_id: int, db: Db, current: CurrentUser) -> Response:
    user = current[0]
    reservation = await db.get(Reservation, reservation_id)
    # Someone else's booking looks the same as a missing one, unless you are admin (FR-20).
    if reservation is None or (reservation.user_id != user.id and user.role != Role.admin):
        raise fail(404, "reservation_not_found", "Бронь не найдена")
    if reservation.status == ReservationStatus.cancelled:
        return Response(status_code=204)  # cancelling twice is fine
    if aware(reservation.start_at) <= utcnow():
        raise fail(409, "already_started", "Бронь уже началась, отменить нельзя")
    reservation.status = ReservationStatus.cancelled
    reservation.cancelled_at = utcnow()
    room = await db.get(Room, reservation.room_id)
    await db.commit()
    await announce(room, reservation, "free")
    return Response(status_code=204)
