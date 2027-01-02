"""Database tables.

Auth tables came from the first version of main.py and keep their names.
Campus and booking tables are new in AIT-21.
"""
from __future__ import annotations

import enum
from datetime import datetime

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    DateTime,
    Enum,
    ForeignKey,
    Index,
    Integer,
    String,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import ExcludeConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .db import Base, utcnow


class Role(str, enum.Enum):
    student = "student"
    teacher = "teacher"
    admin = "admin"


class ReservationStatus(str, enum.Enum):
    confirmed = "confirmed"
    cancelled = "cancelled"


# ---------- auth ----------

class User(Base):
    __tablename__ = "auth_users"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(200))
    email: Mapped[str] = mapped_column(String(320), unique=True, index=True)
    password_hash: Mapped[str] = mapped_column(String(256))
    verified: Mapped[bool] = mapped_column(Boolean, default=False)
    group_name: Mapped[str | None] = mapped_column(String(50), nullable=True)
    student_id: Mapped[str | None] = mapped_column(String(50), nullable=True)
    role: Mapped[Role] = mapped_column(
        Enum(Role, name="user_role", native_enum=False, length=20, create_constraint=True),
        default=Role.student,
        server_default=Role.student.value,
    )


class Verification(Base):
    __tablename__ = "auth_verifications"
    user_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id", ondelete="CASCADE"), primary_key=True)
    code_hash: Mapped[str] = mapped_column(String(64))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    resend_after: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    attempts: Mapped[int] = mapped_column(Integer, default=0)


class LoginSession(Base):
    __tablename__ = "auth_sessions"
    token_hash: Mapped[str] = mapped_column(String(64), primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id", ondelete="CASCADE"), index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


# ---------- campus ----------

class Building(Base):
    __tablename__ = "buildings"
    id: Mapped[int] = mapped_column(primary_key=True)
    code: Mapped[str] = mapped_column(String(20), unique=True)  # "C1"
    name: Mapped[str] = mapped_column(String(200))
    floors: Mapped[list[Floor]] = relationship(back_populates="building")


class Floor(Base):
    __tablename__ = "floors"
    __table_args__ = (UniqueConstraint("building_id", "number"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    building_id: Mapped[int] = mapped_column(ForeignKey("buildings.id", ondelete="CASCADE"), index=True)
    number: Mapped[int] = mapped_column(Integer)
    building: Mapped[Building] = relationship(back_populates="floors")
    rooms: Mapped[list[Room]] = relationship(back_populates="floor")


class Room(Base):
    """A room as the mobile app names it: code "C1.2.233L" = section "C1.2" + number "233L"."""

    __tablename__ = "rooms"
    __table_args__ = (
        CheckConstraint("capacity IS NULL OR capacity > 0", name="capacity_positive"),
    )
    id: Mapped[int] = mapped_column(primary_key=True)
    floor_id: Mapped[int] = mapped_column(ForeignKey("floors.id", ondelete="CASCADE"), index=True)
    code: Mapped[str] = mapped_column(String(30), unique=True)
    section: Mapped[str] = mapped_column(String(20))
    number: Mapped[str] = mapped_column(String(20))
    kind: Mapped[str] = mapped_column(String(50), default="classroom", server_default="classroom")
    capacity: Mapped[int | None] = mapped_column(Integer, nullable=True)
    bookable: Mapped[bool] = mapped_column(Boolean, default=True, server_default=text("true"))
    active: Mapped[bool] = mapped_column(Boolean, default=True, server_default=text("true"))
    floor: Mapped[Floor] = relationship(back_populates="rooms")


class ClassSession(Base):
    """A scheduled class. Students cannot book a room while a class is in it."""

    __tablename__ = "class_sessions"
    __table_args__ = (
        CheckConstraint("end_at > start_at", name="end_after_start"),
    )
    id: Mapped[int] = mapped_column(primary_key=True)
    room_id: Mapped[int] = mapped_column(ForeignKey("rooms.id", ondelete="CASCADE"), index=True)
    title: Mapped[str] = mapped_column(String(200))
    start_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    end_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


# ---------- booking ----------

class Reservation(Base):
    """A room booking. The period is [start_at, end_at): 10:00-11:00 and 11:00-12:00 do not overlap."""

    __tablename__ = "reservations"
    __table_args__ = (
        CheckConstraint("end_at > start_at", name="end_after_start"),
        # Two confirmed bookings of one room can never overlap in time.
        # PostgreSQL checks it inside the transaction, so parallel requests
        # cannot both pass. Needs the btree_gist extension (migration 0002).
        ExcludeConstraint(
            ("room_id", "="),
            (func.tstzrange(text("start_at"), text("end_at"), text("'[)'")), "&&"),
            name="no_overlapping_reservations",
            using="gist",
            where=text("status = 'confirmed'"),
        ).ddl_if(dialect="postgresql"),
    )
    id: Mapped[int] = mapped_column(primary_key=True)
    room_id: Mapped[int] = mapped_column(ForeignKey("rooms.id", ondelete="CASCADE"), index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id", ondelete="CASCADE"), index=True)
    start_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    end_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    status: Mapped[ReservationStatus] = mapped_column(
        Enum(ReservationStatus, name="reservation_status", native_enum=False, length=20, create_constraint=True),
        default=ReservationStatus.confirmed,
        server_default=ReservationStatus.confirmed.value,
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, server_default=func.now())
    cancelled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


# ---------- consultations (AIT-30, AIT-31) ----------

class TeacherProfile(Base):
    """Extra data of a user with role teacher."""

    __tablename__ = "teacher_profiles"
    user_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id", ondelete="CASCADE"), primary_key=True)
    department: Mapped[str] = mapped_column(String(200), default="", server_default="")
    office: Mapped[str | None] = mapped_column(String(50), nullable=True)


class StudentTeacher(Base):
    """Who teaches whom, for the "my teachers" filter. Filled by the admin (later from the schedule)."""

    __tablename__ = "student_teachers"
    student_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id", ondelete="CASCADE"), primary_key=True)
    teacher_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id", ondelete="CASCADE"), primary_key=True)


class ConsultationSlot(Base):
    """A time a teacher is free for one student. Slots of one teacher never overlap."""

    __tablename__ = "consultation_slots"
    __table_args__ = (
        CheckConstraint("end_at > start_at", name="end_after_start"),
        ExcludeConstraint(
            ("teacher_id", "="),
            (func.tstzrange(text("start_at"), text("end_at"), text("'[)'")), "&&"),
            name="no_overlapping_consultation_slots",
            using="gist",
            where=text("NOT cancelled"),
        ).ddl_if(dialect="postgresql"),
    )
    id: Mapped[int] = mapped_column(primary_key=True)
    teacher_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id", ondelete="CASCADE"), index=True)
    start_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    end_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    location: Mapped[str | None] = mapped_column(String(100), nullable=True)
    cancelled: Mapped[bool] = mapped_column(Boolean, default=False, server_default=text("false"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, server_default=func.now())


class ConsultationBooking(Base):
    """A student's place in a slot. At most one confirmed booking per slot (partial unique index)."""

    __tablename__ = "consultation_bookings"
    __table_args__ = (
        Index(
            "uq_consultation_bookings_one_per_slot", "slot_id", unique=True,
            postgresql_where=text("status = 'confirmed'"), sqlite_where=text("status = 'confirmed'"),
        ),
    )
    id: Mapped[int] = mapped_column(primary_key=True)
    slot_id: Mapped[int] = mapped_column(ForeignKey("consultation_slots.id", ondelete="CASCADE"), index=True)
    student_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id", ondelete="CASCADE"), index=True)
    status: Mapped[ReservationStatus] = mapped_column(
        Enum(ReservationStatus, name="consultation_status", native_enum=False, length=20, create_constraint=True),
        default=ReservationStatus.confirmed,
        server_default=ReservationStatus.confirmed.value,
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, server_default=func.now())
    cancelled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
