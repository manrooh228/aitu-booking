"""Teacher consultations.

AIT-30: a teacher publishes free slots; everyone sees teachers and their slots.
AIT-31: a student books a slot, sees their history and can cancel.

The shapes follow the mobile app (mobile-app/lib/campus/repositories.dart):
Teacher(id, name, department, mine), Slot(id, teacher, start, minutes, occupied),
Appointment(slot, teacher, cancelled).
"""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from pydantic import BaseModel, Field
from sqlalchemy import exists, or_, select
from sqlalchemy.exc import DBAPIError

from .auth import CurrentUser, require_role
from .db import Db, utcnow
from .models import (
    ConsultationBooking, ConsultationSlot, ReservationStatus, Role, StudentTeacher, TeacherProfile, User,
)

router = APIRouter(tags=["consultations"])

MAX_AHEAD = timedelta(days=30)   # a teacher plans at most 30 days ahead
TAKEN_STATES = {"23505", "23P01", "40P01"}  # unique / exclusion violation, deadlock between the checks

Teacher = Annotated[User, Depends(require_role(Role.teacher))]


def fail(code: int, reason: str, message: str) -> HTTPException:
    return HTTPException(code, {"code": reason, "message": message})


def sqlstate(error: DBAPIError) -> str | None:
    orig = error.orig
    return getattr(orig, "sqlstate", None) or getattr(getattr(orig, "__cause__", None), "sqlstate", None)


def aware(value: datetime) -> datetime:
    """SQLite (unit tests) gives times back without a zone; they are stored in UTC."""
    return value if value.tzinfo else value.replace(tzinfo=timezone.utc)


# ---------- shapes ----------

class TeacherOut(BaseModel):
    id: int
    name: str
    department: str
    office: str | None = None
    mine: bool = False


class SlotOut(BaseModel):
    id: int
    teacher: int
    start: datetime
    minutes: int
    location: str | None = None
    occupied: bool


class StudentOut(BaseModel):
    name: str
    email: str


class TeacherSlotOut(SlotOut):
    """What the teacher sees about their own slot: also who booked it."""

    cancelled: bool
    student: StudentOut | None = None


class SlotsIn(BaseModel):
    start: datetime
    minutes: int = Field(ge=5, le=120)
    repeat: int = Field(default=1, ge=1, le=12, description="Сколько слотов подряд, например 3 по 20 минут")
    location: str | None = Field(default=None, max_length=100)


class BookingIn(BaseModel):
    slot: int


class BookingOut(BaseModel):
    id: int
    status: ReservationStatus
    slot: SlotOut
    teacher: TeacherOut


def slot_out(slot: ConsultationSlot, occupied: bool) -> SlotOut:
    start, end = aware(slot.start_at), aware(slot.end_at)
    return SlotOut(
        id=slot.id, teacher=slot.teacher_id, start=start,
        minutes=int((end - start).total_seconds() // 60), location=slot.location, occupied=occupied,
    )


def is_booked():
    return exists().where(
        ConsultationBooking.slot_id == ConsultationSlot.id,
        ConsultationBooking.status == ReservationStatus.confirmed,
    )


def my_teacher(student_id: int):
    """A teacher is "mine" if the admin linked us, or if I already went to their consultation."""
    linked = exists().where(StudentTeacher.student_id == student_id, StudentTeacher.teacher_id == User.id)
    visited = exists().where(
        ConsultationBooking.student_id == student_id,
        ConsultationBooking.slot_id == ConsultationSlot.id,
        ConsultationSlot.teacher_id == User.id,
    )
    return or_(linked, visited)


async def teacher_out(db, teacher_id: int, student_id: int) -> TeacherOut:
    row = (await db.execute(
        select(User, TeacherProfile, my_teacher(student_id))
        .outerjoin(TeacherProfile, TeacherProfile.user_id == User.id)
        .where(User.id == teacher_id)
    )).one()
    user, profile, mine = row
    return TeacherOut(id=user.id, name=user.name, department=profile.department if profile else "",
                      office=profile.office if profile else None, mine=bool(mine))


# ---------- AIT-30: teachers and their slots ----------

@router.get("/teachers", response_model=list[TeacherOut])
async def teachers(db: Db, current: CurrentUser, mine: bool = False) -> list[TeacherOut]:
    """All teachers. ?mine=true keeps only "my teachers"."""
    student_id = current[0].id
    query = (
        select(User, TeacherProfile, my_teacher(student_id).label("mine"))
        .outerjoin(TeacherProfile, TeacherProfile.user_id == User.id)
        .where(User.role == Role.teacher)
        .order_by(User.name)
    )
    if mine:
        query = query.where(my_teacher(student_id))
    return [
        TeacherOut(id=user.id, name=user.name, department=profile.department if profile else "",
                   office=profile.office if profile else None, mine=bool(is_mine))
        for user, profile, is_mine in (await db.execute(query)).all()
    ]


@router.get("/teachers/{teacher_id}/slots", response_model=list[SlotOut])
async def teacher_slots(teacher_id: int, db: Db, current: CurrentUser) -> list[SlotOut]:
    """Upcoming slots of a teacher (not cancelled, not started), with occupied flag."""
    teacher = await db.get(User, teacher_id)
    if teacher is None or teacher.role != Role.teacher:
        raise fail(404, "teacher_not_found", "Преподаватель не найден")
    rows = (await db.execute(
        select(ConsultationSlot, is_booked())
        .where(ConsultationSlot.teacher_id == teacher_id, ~ConsultationSlot.cancelled,
               ConsultationSlot.start_at > utcnow())
        .order_by(ConsultationSlot.start_at)
    )).all()
    return [slot_out(slot, bool(booked)) for slot, booked in rows]


@router.post("/consultations/slots", response_model=list[TeacherSlotOut], status_code=status.HTTP_201_CREATED)
async def create_slots(data: SlotsIn, db: Db, teacher: Teacher) -> list[TeacherSlotOut]:
    """Teacher publishes one slot or several in a row (repeat)."""
    if data.start.tzinfo is None:
        raise fail(422, "bad_time", "Время должно быть с часовым поясом")
    start = data.start.astimezone(timezone.utc)
    length = timedelta(minutes=data.minutes)
    end = start + length * data.repeat
    now = utcnow()
    if start <= now or end > now + MAX_AHEAD:
        raise fail(422, "outside_window", "Слоты можно создавать от текущего момента до 30 дней вперёд")

    overlap = await db.scalar(select(ConsultationSlot.id).where(
        ConsultationSlot.teacher_id == teacher.id, ~ConsultationSlot.cancelled,
        ConsultationSlot.start_at < end, ConsultationSlot.end_at > start,
    ).limit(1))
    if overlap:
        raise fail(409, "slot_overlap", "Это время пересекается с другим вашим слотом")

    slots = [
        ConsultationSlot(teacher_id=teacher.id, start_at=start + length * i, end_at=start + length * (i + 1),
                         location=data.location)
        for i in range(data.repeat)
    ]
    db.add_all(slots)
    try:
        await db.commit()
    except DBAPIError as error:
        await db.rollback()
        if sqlstate(error) in TAKEN_STATES:
            raise fail(409, "slot_overlap", "Это время пересекается с другим вашим слотом") from error
        raise
    return [TeacherSlotOut(**slot_out(slot, False).model_dump(), cancelled=False) for slot in slots]


@router.get("/consultations/slots/mine", response_model=list[TeacherSlotOut])
async def my_slots(db: Db, teacher: Teacher, scope: Annotated[str, Query(pattern="^(upcoming|all)$")] = "upcoming"):
    """Teacher's own slots and who booked them."""
    query = (
        select(ConsultationSlot, User)
        .outerjoin(ConsultationBooking, (ConsultationBooking.slot_id == ConsultationSlot.id)
                   & (ConsultationBooking.status == ReservationStatus.confirmed))
        .outerjoin(User, User.id == ConsultationBooking.student_id)
        .where(ConsultationSlot.teacher_id == teacher.id)
        .order_by(ConsultationSlot.start_at)
    )
    if scope == "upcoming":
        query = query.where(~ConsultationSlot.cancelled, ConsultationSlot.end_at > utcnow())
    result = []
    for slot, student in (await db.execute(query)).all():
        result.append(TeacherSlotOut(
            **slot_out(slot, student is not None).model_dump(), cancelled=slot.cancelled,
            student=StudentOut(name=student.name, email=student.email) if student else None,
        ))
    return result


@router.delete("/consultations/slots/{slot_id}", status_code=status.HTTP_204_NO_CONTENT)
async def cancel_slot(slot_id: int, db: Db, teacher: Teacher) -> Response:
    """Teacher removes a slot. A student's booking in it is cancelled too."""
    slot = await db.get(ConsultationSlot, slot_id)
    if slot is None or slot.teacher_id != teacher.id:
        raise fail(404, "slot_not_found", "Слот не найден")
    if slot.cancelled:
        return Response(status_code=204)
    if aware(slot.start_at) <= utcnow():
        raise fail(409, "already_started", "Слот уже начался")
    slot.cancelled = True
    for booking in (await db.scalars(select(ConsultationBooking).where(
        ConsultationBooking.slot_id == slot.id, ConsultationBooking.status == ReservationStatus.confirmed,
    ))).all():
        booking.status = ReservationStatus.cancelled
        booking.cancelled_at = utcnow()
    await db.commit()
    return Response(status_code=204)


# ---------- AIT-31: student books and cancels ----------

@router.post("/consultations/bookings", response_model=BookingOut, status_code=status.HTTP_201_CREATED)
async def book(data: BookingIn, db: Db, current: CurrentUser) -> BookingOut:
    student = current[0]
    if student.role != Role.student:
        raise fail(403, "students_only", "Записываться на консультацию могут только студенты")
    slot = await db.get(ConsultationSlot, data.slot)
    if slot is None or slot.cancelled:
        raise fail(404, "slot_not_found", "Слот не найден")
    if aware(slot.start_at) <= utcnow():
        raise fail(422, "slot_started", "Этот слот уже начался")
    if await db.scalar(select(is_booked()).where(ConsultationSlot.id == slot.id)):
        raise fail(409, "slot_taken", "Этот слот уже занят")

    booking = ConsultationBooking(slot_id=slot.id, student_id=student.id)
    db.add(booking)
    try:
        await db.commit()
    except DBAPIError as error:
        await db.rollback()
        if sqlstate(error) in TAKEN_STATES:  # another student took it at the same moment
            raise fail(409, "slot_taken", "Этот слот уже занят") from error
        raise
    return BookingOut(id=booking.id, status=booking.status, slot=slot_out(slot, True),
                      teacher=await teacher_out(db, slot.teacher_id, student.id))


@router.get("/consultations/bookings/me", response_model=list[BookingOut])
async def my_bookings(db: Db, current: CurrentUser) -> list[BookingOut]:
    """All my consultations: upcoming, past and cancelled (the app splits them into tabs)."""
    student_id = current[0].id
    rows = (await db.execute(
        select(ConsultationBooking, ConsultationSlot)
        .join(ConsultationSlot, ConsultationSlot.id == ConsultationBooking.slot_id)
        .where(ConsultationBooking.student_id == student_id)
        .order_by(ConsultationSlot.start_at.desc())
    )).all()
    teachers: dict[int, TeacherOut] = {}
    result = []
    for booking, slot in rows:
        if slot.teacher_id not in teachers:
            teachers[slot.teacher_id] = await teacher_out(db, slot.teacher_id, student_id)
        result.append(BookingOut(
            id=booking.id, status=booking.status,
            slot=slot_out(slot, booking.status == ReservationStatus.confirmed),
            teacher=teachers[slot.teacher_id],
        ))
    return result


@router.delete("/consultations/bookings/{booking_id}", status_code=status.HTTP_204_NO_CONTENT)
async def cancel_booking(booking_id: int, db: Db, current: CurrentUser) -> Response:
    booking = await db.get(ConsultationBooking, booking_id)
    if booking is None or booking.student_id != current[0].id:
        raise fail(404, "booking_not_found", "Запись не найдена")
    if booking.status == ReservationStatus.cancelled:
        return Response(status_code=204)
    slot = await db.get(ConsultationSlot, booking.slot_id)
    if aware(slot.start_at) <= utcnow():
        raise fail(409, "already_started", "Консультация уже началась, отменить нельзя")
    booking.status = ReservationStatus.cancelled
    booking.cancelled_at = utcnow()
    await db.commit()
    return Response(status_code=204)
