"""Tables. Money is always in paise (₹1 = 100 paise); times are UTC."""
from __future__ import annotations

import secrets
import uuid
from datetime import datetime, timezone

from sqlalchemy import JSON, Boolean, DateTime, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .db import Base


def _id() -> str:
    return uuid.uuid4().hex


def _now() -> datetime:
    return datetime.now(timezone.utc)


def new_token() -> str:
    return secrets.token_urlsafe(24)


class Partner(Base):
    """A café/restaurant, florist or chocolate shop that works with Starlit."""
    __tablename__ = "partners"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=_id)
    kind: Mapped[str] = mapped_column(String(16))                 # venue | florist | chocolatier
    name: Mapped[str] = mapped_column(String(120))
    email: Mapped[str] = mapped_column(String(200), default="")
    phone: Mapped[str] = mapped_column(String(20), default="")
    city: Mapped[str] = mapped_column(String(60), default="Bengaluru")
    status: Mapped[str] = mapped_column(String(16), default="pending")   # pending | active | suspended
    commission_bps: Mapped[int] = mapped_column(Integer, default=1500)   # 1500 = 15%
    vendor_key: Mapped[str | None] = mapped_column(String(80), unique=True, nullable=True)  # shop items' "vendor"
    portal_token_hash: Mapped[str | None] = mapped_column(String(64), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)

    venues: Mapped[list["VenueListing"]] = relationship(back_populates="partner")


class VenueListing(Base):
    """A partner's bookable venue. `id` is the same as the Firestore venue id."""
    __tablename__ = "venues"

    id: Mapped[str] = mapped_column(String(80), primary_key=True)
    partner_id: Mapped[str] = mapped_column(ForeignKey("partners.id"))
    name: Mapped[str] = mapped_column(String(120))
    area: Mapped[str] = mapped_column(String(80), default="")
    city: Mapped[str] = mapped_column(String(60), default="Bengaluru")
    tz: Mapped[str] = mapped_column(String(40), default="Asia/Kolkata")
    opens: Mapped[str] = mapped_column(String(5), default="09:00")
    closes: Mapped[str] = mapped_column(String(5), default="22:00")
    closed_on: Mapped[list] = mapped_column(JSON, default=list)        # ISO weekdays, 1 = Monday
    tables_per_slot: Mapped[int] = mapped_column(Integer, default=2)   # tables for two, per 30-minute slot
    deposit_paise: Mapped[int] = mapped_column(Integer, default=50000)  # ₹500, credited to the bill
    auto_confirm: Mapped[bool] = mapped_column(Boolean, default=True)   # False: the venue confirms each one
    lead_minutes: Mapped[int] = mapped_column(Integer, default=120)
    active: Mapped[bool] = mapped_column(Boolean, default=True)

    partner: Mapped[Partner] = relationship(back_populates="venues")


class Blackout(Base):
    """Times a venue takes no bookings (private event, holiday...)."""
    __tablename__ = "blackouts"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=_id)
    venue_id: Mapped[str] = mapped_column(ForeignKey("venues.id"))
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    reason: Mapped[str] = mapped_column(String(120), default="")


class Booking(Base):
    """A table for a date.

    held -> (deposit paid) -> confirmed, or requested -> confirmed | declined   (venue decides)
    any open state -> cancelled | expired;  confirmed -> checked_in | no_show
    """
    __tablename__ = "bookings"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=_id)
    venue_id: Mapped[str] = mapped_column(ForeignKey("venues.id"))
    pair_id: Mapped[str] = mapped_column(String(80))
    date_id: Mapped[str | None] = mapped_column(String(80), nullable=True, index=True)
    users: Mapped[list] = mapped_column(JSON, default=list)
    names: Mapped[dict] = mapped_column(JSON, default=dict)
    created_by: Mapped[str] = mapped_column(String(128))
    slot: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    party_size: Mapped[int] = mapped_column(Integer, default=2)
    status: Mapped[str] = mapped_column(String(16), default="held")
    hold_expires_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    deposit_paise: Mapped[int] = mapped_column(Integer, default=0)
    qr_token: Mapped[str] = mapped_column(String(64), unique=True, default=new_token)
    checked_in_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    cancelled_by: Mapped[str | None] = mapped_column(String(128), nullable=True)
    note: Mapped[str] = mapped_column(String(200), default="")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now, onupdate=_now)

    venue: Mapped[VenueListing] = relationship()


class Payment(Base):
    """Money in: a table deposit or a flowers & chocolates order."""
    __tablename__ = "payments"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=_id)
    purpose: Mapped[str] = mapped_column(String(16))                  # deposit | gift
    booking_id: Mapped[str | None] = mapped_column(ForeignKey("bookings.id"), nullable=True)
    order_ref: Mapped[str | None] = mapped_column(String(200), nullable=True, index=True)  # "uid/dateId" for gifts
    lines: Mapped[list] = mapped_column(JSON, default=list)            # [{vendor, paise}] for gifts
    details: Mapped[dict] = mapped_column(JSON, default=dict)          # gifts: what to deliver, where, when
    fulfilment: Mapped[dict] = mapped_column(JSON, default=dict)       # gifts: vendor -> "delivered"
    amount_paise: Mapped[int] = mapped_column(Integer)
    currency: Mapped[str] = mapped_column(String(3), default="INR")
    status: Mapped[str] = mapped_column(String(16), default="created")  # created | paid | failed | cancelled
    provider: Mapped[str] = mapped_column(String(16), default="fake")
    provider_link_id: Mapped[str | None] = mapped_column(String(64), unique=True, nullable=True)
    provider_payment_id: Mapped[str | None] = mapped_column(String(64), nullable=True)
    pay_url: Mapped[str] = mapped_column(Text, default="")
    refunded_paise: Mapped[int] = mapped_column(Integer, default=0)
    created_by: Mapped[str] = mapped_column(String(128))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)
    paid_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class Refund(Base):
    __tablename__ = "refunds"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=_id)
    payment_id: Mapped[str] = mapped_column(ForeignKey("payments.id"))
    amount_paise: Mapped[int] = mapped_column(Integer)
    reason: Mapped[str] = mapped_column(String(120), default="")
    provider_refund_id: Mapped[str | None] = mapped_column(String(64), nullable=True)
    status: Mapped[str] = mapped_column(String(16), default="pending")  # pending | processed | failed
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)


class LedgerEntry(Base):
    """What each partner earned (sale) or gave back (refund), and Starlit's commission on it."""
    __tablename__ = "ledger"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=_id)
    partner_id: Mapped[str] = mapped_column(ForeignKey("partners.id"), index=True)
    payment_id: Mapped[str] = mapped_column(ForeignKey("payments.id"))
    booking_id: Mapped[str | None] = mapped_column(String(32), nullable=True)
    kind: Mapped[str] = mapped_column(String(8))                       # sale | refund
    gross_paise: Mapped[int] = mapped_column(Integer)                  # negative for refunds
    commission_paise: Mapped[int] = mapped_column(Integer)
    net_paise: Mapped[int] = mapped_column(Integer)
    payout_id: Mapped[str | None] = mapped_column(ForeignKey("payouts.id"), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)


class Payout(Base):
    __tablename__ = "payouts"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=_id)
    partner_id: Mapped[str] = mapped_column(ForeignKey("partners.id"))
    amount_paise: Mapped[int] = mapped_column(Integer)
    status: Mapped[str] = mapped_column(String(16), default="pending")  # pending | paid
    reference: Mapped[str] = mapped_column(String(120), default="")    # bank transfer UTR etc.
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)
    paid_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class WebhookEvent(Base):
    """Every provider event we've handled, so a retried webhook is applied once."""
    __tablename__ = "webhook_events"
    __table_args__ = (UniqueConstraint("provider", "event_id"),)

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=_id)
    provider: Mapped[str] = mapped_column(String(16))
    event_id: Mapped[str] = mapped_column(String(80))
    event: Mapped[str] = mapped_column(String(60))
    received_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)


class PlaceCache(Base):
    """Google Places search results, kept for a day to save calls."""
    __tablename__ = "place_cache"

    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    payload: Mapped[list] = mapped_column(JSON)
    fetched_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)
