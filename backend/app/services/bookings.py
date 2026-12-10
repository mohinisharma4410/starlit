"""Table bookings for dates, from reservation to check-in.

  held       waiting for the deposit (HOLD_MINUTES), the table is kept meanwhile
  requested  deposit paid (or none needed); the venue confirms it itself
  confirmed  table reserved
  checked_in the venue scanned the QR: counts as "We met" for the first date
  declined | cancelled | expired | no_show

Cancellation refunds: 24 h or more before: all of it; 2 h or more: half; later: none.
A venue declining always refunds everything.
"""
from __future__ import annotations

from datetime import datetime, timedelta

from sqlalchemy import select

from ..db import utc
from ..errors import ApiError
from ..models import Booking, Payment, VenueListing
from . import payments
from .availability import HOLD_MINUTES, is_bookable
from .context import Ctx

OPEN = ("held", "requested", "confirmed")
CHECKIN_EARLY = timedelta(hours=2)
CHECKIN_LATE = timedelta(hours=4)


def _as_dt(v) -> datetime | None:
    if isinstance(v, datetime):
        return utc(v)
    if isinstance(v, (int, float)):
        from datetime import timezone

        return datetime.fromtimestamp(v / 1000, tz=timezone.utc)
    return None


def deposit_payment(ctx: Ctx, b: Booking) -> Payment | None:
    return ctx.s.scalars(select(Payment).where(Payment.booking_id == b.id, Payment.purpose == "deposit")
                         .order_by(Payment.created_at.desc())).first()


def dto(ctx: Ctx, b: Booking) -> dict:
    """What the app (and Firestore) sees."""
    p = deposit_payment(ctx, b)
    venue = ctx.s.get(VenueListing, b.venue_id)
    out = {
        "id": b.id, "status": b.status, "venueId": b.venue_id, "venueName": venue.name if venue else "",
        "dateId": b.date_id, "pairId": b.pair_id, "users": list(b.users or []), "slot": utc(b.slot).isoformat(),
        "depositPaise": b.deposit_paise, "venueConfirms": bool(venue and not venue.auto_confirm),
        "refundPaise": p.refunded_paise if p else 0,
    }
    if b.status == "held" and p and p.status == "created":
        out["payUrl"] = p.pay_url
        out["holdExpiresAt"] = utc(b.hold_expires_at).isoformat() if b.hold_expires_at else None
    if b.status in ("confirmed", "checked_in"):
        out["qrUrl"] = f"{ctx.settings.public_base_url}/partner/checkin/{b.qr_token}"
    return out


def _sync(ctx: Ctx, b: Booking) -> dict:
    d = dto(ctx, b)
    ctx.later(lambda: ctx.bridge.booking_changed(d))
    return d


def _live(ctx: Ctx, b: Booking) -> bool:
    if b.status == "held":
        return bool(b.hold_expires_at) and utc(b.hold_expires_at) > ctx.now
    return b.status in ("requested", "confirmed", "checked_in")


def for_date(ctx: Ctx, date_id: str) -> Booking | None:
    rows = ctx.s.scalars(select(Booking).where(Booking.date_id == date_id).order_by(Booking.created_at.desc())).all()
    return next((b for b in rows if _live(ctx, b)), None)


def reserve(ctx: Ctx, uid: str, date_id: str) -> dict:
    """Reserve the table for a confirmed date, at its venue and time."""
    d = ctx.bridge.get_date(date_id) if date_id else None
    if not d or uid not in (d.get("users") or []):
        raise ApiError(404, "not-found", "That date isn't available.")
    if d.get("status") != "accepted":
        raise ApiError(409, "not-confirmed", "Reserve a table once you've both said yes.")
    slot = _as_dt(d.get("slot"))
    venue = ctx.s.get(VenueListing, d.get("venueId") or "")
    if not venue or not venue.active or venue.partner.status != "active":
        raise ApiError(409, "not-partner", "This place doesn't take bookings through Starlit yet.")
    existing = for_date(ctx, date_id)
    if existing:
        return dto(ctx, existing)

    # Serialise bookings per venue (PostgreSQL row lock; a no-op on SQLite).
    ctx.s.execute(select(VenueListing).where(VenueListing.id == venue.id).with_for_update())
    if not slot or not is_bookable(ctx.s, venue, slot, ctx.now):
        raise ApiError(409, "full", f"{venue.name} is fully booked then. Try moving your date to another time.")

    people = d.get("people") or {}
    b = Booking(venue_id=venue.id, pair_id=d.get("pairId") or "", date_id=date_id, users=list(d["users"]),
                names={u: (people.get(u) or {}).get("name", "") for u in d["users"]}, created_by=uid, slot=slot,
                deposit_paise=venue.deposit_paise, created_at=ctx.now, updated_at=ctx.now)
    if venue.deposit_paise > 0:
        b.status, b.hold_expires_at = "held", ctx.now + timedelta(minutes=HOLD_MINUTES)
        ctx.s.add(b)
        ctx.s.flush()
        payments.start_deposit(ctx, b, venue)
    else:
        b.status = "confirmed" if venue.auto_confirm else "requested"
        ctx.s.add(b)
        ctx.s.flush()
    return _sync(ctx, b)


def get_for(ctx: Ctx, uid: str, booking_id: str) -> Booking:
    b = ctx.s.get(Booking, booking_id)
    if not b or uid not in (b.users or []):
        raise ApiError(404, "not-found", "That booking isn't available.")
    return b


def deposit_paid(ctx: Ctx, b: Booking) -> None:
    """Called when the deposit comes in (webhook)."""
    venue = ctx.s.get(VenueListing, b.venue_id)
    late_but_free = b.status == "expired" and is_bookable(ctx.s, venue, utc(b.slot), ctx.now)
    if b.status == "held" or late_but_free:
        b.status = "confirmed" if venue.auto_confirm else "requested"
        b.hold_expires_at = None
    else:
        # Paid for a booking that's gone (cancelled, or the table was taken): all of it back.
        p = deposit_payment(ctx, b)
        payments.refund_deposit(ctx, b, p.amount_paise - p.refunded_paise, "paid after the booking closed")
    _sync(ctx, b)


def refund_for_cancel(slot: datetime, now: datetime, deposit: int) -> int:
    hours = (slot - now).total_seconds() / 3600
    if hours >= 24:
        return deposit
    if hours >= 2:
        return deposit // 2
    return 0


def cancel(ctx: Ctx, uid: str, booking_id: str) -> dict:
    b = get_for(ctx, uid, booking_id)
    if b.status not in OPEN:
        raise ApiError(409, "closed", "This booking can't be cancelled any more.")
    p = deposit_payment(ctx, b)
    prev = b.status
    b.status, b.cancelled_by = "cancelled", uid
    if prev == "held":
        if p and p.status == "created":
            p.status = "cancelled"
    elif p and p.status == "paid":
        # Not confirmed by the venue yet: everything back.
        amount = p.amount_paise if prev == "requested" else refund_for_cancel(utc(b.slot), ctx.now, p.amount_paise)
        if amount:
            payments.refund_deposit(ctx, b, amount, "cancelled by guest")
    return _sync(ctx, b)


def venue_decides(ctx: Ctx, partner_id: str, booking_id: str, accept: bool) -> dict:
    b = ctx.s.get(Booking, booking_id)
    if not b or b.venue.partner_id != partner_id:
        raise ApiError(404, "not-found", "No such booking.")
    if b.status != "requested":
        raise ApiError(409, "closed", "This booking isn't waiting for you.")
    if accept:
        b.status = "confirmed"
    else:
        b.status = "declined"
        p = deposit_payment(ctx, b)
        if p and p.status == "paid":
            payments.refund_deposit(ctx, b, p.amount_paise - p.refunded_paise, "declined by venue")
    return _sync(ctx, b)


def check_in(ctx: Ctx, partner_id: str, qr_token: str) -> dict:
    b = ctx.s.scalars(select(Booking).where(Booking.qr_token == qr_token)).first()
    if not b or b.venue.partner_id != partner_id:
        raise ApiError(404, "not-found", "This code isn't for your venue.")
    if b.status == "checked_in":
        return dto(ctx, b)
    if b.status != "confirmed":
        raise ApiError(409, "closed", "This booking isn't confirmed.")
    slot = utc(b.slot)
    if not slot - CHECKIN_EARLY <= ctx.now <= slot + CHECKIN_LATE:
        raise ApiError(409, "wrong-time", "Check-in opens 2 hours before the booking and closes 4 hours after.")
    b.status, b.checked_in_at = "checked_in", ctx.now
    d = _sync(ctx, b)
    at = ctx.now
    ctx.later(lambda: ctx.bridge.checked_in(d, at))
    return d


def no_show(ctx: Ctx, partner_id: str, booking_id: str) -> dict:
    b = ctx.s.get(Booking, booking_id)
    if not b or b.venue.partner_id != partner_id:
        raise ApiError(404, "not-found", "No such booking.")
    if b.status != "confirmed" or ctx.now < utc(b.slot) + timedelta(hours=1):
        raise ApiError(409, "too-early", "You can mark a no-show an hour after the booking time.")
    b.status = "no_show"  # the deposit stays with the venue
    return _sync(ctx, b)


def expire_holds(ctx: Ctx) -> int:
    rows = ctx.s.scalars(select(Booking).where(Booking.status == "held")).all()
    n = 0
    for b in rows:
        if b.hold_expires_at and utc(b.hold_expires_at) <= ctx.now:
            b.status = "expired"
            p = deposit_payment(ctx, b)
            if p and p.status == "created":
                p.status = "cancelled"
            _sync(ctx, b)
            n += 1
    return n


def date_called_off(ctx: Ctx, date_id: str) -> dict:
    """The date was cancelled or declined in the app: release its table (deposit
    refunded by the usual rule) and refund any surprises paid for it in full."""
    out = {"bookings": 0, "gifts": 0}
    b = for_date(ctx, date_id)
    if b and b.status in OPEN:
        p = deposit_payment(ctx, b)
        prev = b.status
        b.status, b.cancelled_by = "cancelled", "date-cancelled"
        if prev == "held" and p and p.status == "created":
            p.status = "cancelled"
        elif p and p.status == "paid":
            amount = p.amount_paise if prev == "requested" else refund_for_cancel(utc(b.slot), ctx.now, p.amount_paise)
            payments.refund_deposit(ctx, b, amount, "date cancelled")
        _sync(ctx, b)
        out["bookings"] = 1
    gifts = ctx.s.scalars(select(Payment).where(Payment.purpose == "gift", Payment.order_ref.like(f"%/{date_id}"),
                                                Payment.status == "paid")).all()
    for p in gifts:
        payments.refund(ctx, p, p.amount_paise - p.refunded_paise, "date cancelled")
        uid = (p.order_ref or "/").split("/", 1)[0]
        d = payments._gift_dto(p)
        ctx.later(lambda uid=uid, d=d: ctx.bridge.gift_payment_changed(uid, date_id, d))
        out["gifts"] += 1
    return out
