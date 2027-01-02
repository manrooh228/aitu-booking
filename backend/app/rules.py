"""Booking rules shared by availability (AIT-25) and booking (AIT-26).

They match the mobile app (mobile-app/lib/booking/booking_repository.dart):
a slot is one hour, starts on a full hour, and can be booked from 1 to 72
hours ahead.
"""
from __future__ import annotations

from datetime import datetime, timedelta, timezone

SLOT = timedelta(hours=1)
MIN_LEAD = timedelta(hours=1)
MAX_LEAD = timedelta(hours=72)


class SlotError(ValueError):
    """The requested slot start is not a valid slot."""


def slot_bounds(start: datetime) -> tuple[datetime, datetime]:
    """Check the slot start and return [start, end) in UTC."""
    if start.tzinfo is None:
        raise SlotError("Время должно быть с часовым поясом, например 2027-01-05T14:00:00+05:00")
    if start.minute or start.second or start.microsecond:
        raise SlotError("Слот начинается ровно в начале часа")
    start = start.astimezone(timezone.utc)
    return start, start + SLOT


def in_booking_window(start: datetime, now: datetime) -> bool:
    lead = start - now
    return MIN_LEAD <= lead <= MAX_LEAD
