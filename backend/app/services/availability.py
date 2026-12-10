"""Which table times a partner venue can still take.

Same slot rules as the app and the Phase 4 server (30-minute slots from opening
until an hour before closing, at least `lead_minutes` ahead, up to 14 days),
plus the real limits: tables per slot, bookings already taken, blackouts.
"""
from __future__ import annotations

from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.orm import Session

from ..db import utc
from ..models import Blackout, Booking, VenueListing

SLOT_MINUTES = 30
MAX_AHEAD_DAYS = 14
HOLD_MINUTES = 20           # time to pay the deposit (Razorpay links live 15+ min)
TAKEN = ("requested", "confirmed", "checked_in")   # plus "held" while the hold lasts


def _hm(s: str) -> int:
    h, m = s.split(":")
    return int(h) * 60 + int(m)


def local_day(venue: VenueListing, at: datetime) -> date:
    return at.astimezone(ZoneInfo(venue.tz)).date()


def all_slots(venue: VenueListing, day: date, now: datetime) -> list[datetime]:
    """Every slot the venue's hours allow on `day` (local), as UTC instants."""
    if day.isoweekday() in (venue.closed_on or []):
        return []
    ahead = (day - local_day(venue, now)).days
    if ahead < 0 or ahead >= MAX_AHEAD_DAYS:
        return []
    tz = ZoneInfo(venue.tz)
    first, last = _hm(venue.opens), _hm(venue.closes) - 60
    earliest = now + timedelta(minutes=venue.lead_minutes)
    out = []
    for m in range(first, last + 1, SLOT_MINUTES):
        t = datetime(day.year, day.month, day.day, m // 60, m % 60, tzinfo=tz).astimezone(timezone.utc)
        if t >= earliest:
            out.append(t)
    return out


def taken_at(s: Session, venue_id: str, slots: list[datetime], now: datetime) -> dict[datetime, int]:
    if not slots:
        return {}
    rows = s.scalars(select(Booking).where(
        Booking.venue_id == venue_id, Booking.slot >= min(slots), Booking.slot <= max(slots))).all()
    counts: dict[datetime, int] = {}
    for b in rows:
        live_hold = b.status == "held" and b.hold_expires_at and utc(b.hold_expires_at) > now
        if b.status in TAKEN or live_hold:
            counts[utc(b.slot)] = counts.get(utc(b.slot), 0) + 1
    return counts


def blacked_out(s: Session, venue_id: str, slot: datetime) -> bool:
    rows = s.scalars(select(Blackout).where(Blackout.venue_id == venue_id)).all()
    return any(utc(b.starts_at) <= slot < utc(b.ends_at) for b in rows)


def availability(s: Session, venue: VenueListing, day: date, now: datetime) -> list[dict]:
    """[{at, tablesLeft}] for slots with at least one table left."""
    slots = all_slots(venue, day, now)
    taken = taken_at(s, venue.id, slots, now)
    out = []
    for t in slots:
        left = venue.tables_per_slot - taken.get(t, 0)
        if left > 0 and not blacked_out(s, venue.id, t):
            out.append({"at": t, "tablesLeft": left})
    return out


def is_bookable(s: Session, venue: VenueListing, slot: datetime, now: datetime) -> bool:
    slot = utc(slot)
    return any(x["at"] == slot for x in availability(s, venue, local_day(venue, slot), now))
