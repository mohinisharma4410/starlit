"""The partner portal: a café's bookings (confirm / decline / no-show), QR
check-in, closing times, and earnings. Sign-in is a magic link from the admin panel."""
from __future__ import annotations

import hashlib
from datetime import datetime, time, timedelta
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Form, Request
from fastapi.responses import HTMLResponse, RedirectResponse
from sqlalchemy import select

from ..db import utc
from ..errors import ApiError
from ..main import TEMPLATES, CtxDep
from ..models import Blackout, Booking, Partner, Payment, Payout, VenueListing
from ..services import bookings, ledger, payments
from ..services.context import Ctx
from .admin import same_site

router = APIRouter(prefix="/partner")


def _partner(request: Request, ctx: Ctx) -> Partner:
    pid = request.session.get("partner_id")
    p = ctx.s.get(Partner, pid) if pid else None
    if not p or p.status != "active":
        raise ApiError(401, "signed-out", "Open your partner sign-in link on this phone first.")
    if request.method == "POST":
        same_site(request)
    return p


def _back(url: str = "/partner") -> RedirectResponse:
    return RedirectResponse(url, status_code=303)


@router.get("/login/{token}")
def login(token: str, request: Request, ctx: Ctx = CtxDep):
    h = hashlib.sha256(token.encode()).hexdigest()
    p = ctx.s.scalars(select(Partner).where(Partner.portal_token_hash == h)).first()
    if not p or p.status != "active":
        raise ApiError(401, "bad-link", "This sign-in link doesn't work. Ask Starlit for a new one.")
    request.session["partner_id"] = p.id
    return _back()


@router.get("/logout")
def logout(request: Request):
    request.session.clear()
    return TEMPLATES.TemplateResponse(request, "message.html", {"title": "Signed out", "message": "See you soon."})


@router.get("", response_class=HTMLResponse)
def home(request: Request, ctx: Ctx = CtxDep):
    p = _partner(request, ctx)
    venue_ids = [v.id for v in p.venues]
    since = ctx.now - timedelta(hours=12)
    rows = ctx.s.scalars(select(Booking).where(Booking.venue_id.in_(venue_ids), Booking.slot >= since)
                         .order_by(Booking.slot)).all() if venue_ids else []
    shown = [b for b in rows if b.status in ("requested", "confirmed", "checked_in", "no_show")]
    blackouts = ctx.s.scalars(select(Blackout).where(Blackout.venue_id.in_(venue_ids), Blackout.ends_at >= ctx.now)
                              .order_by(Blackout.starts_at)).all() if venue_ids else []
    payouts = ctx.s.scalars(select(Payout).where(Payout.partner_id == p.id).order_by(Payout.created_at.desc())).all()
    deliveries = []
    if p.vendor_key:
        paid = ctx.s.scalars(select(Payment).where(Payment.purpose == "gift", Payment.status == "paid")
                             .order_by(Payment.created_at.desc()).limit(300)).all()
        for pay in paid:
            mine = [i for i in (pay.details or {}).get("items", []) if i.get("vendor") == p.vendor_key]
            if mine and pay.refunded_paise < pay.amount_paise:
                deliveries.append({"payment": pay, "items": mine, "d": pay.details or {},
                                   "done": (pay.fulfilment or {}).get(p.vendor_key) == "delivered"})
    return TEMPLATES.TemplateResponse(request, "partner_home.html", {
        "p": p, "bookings": shown, "deliveries": deliveries,
        "ist": lambda iso: datetime.fromisoformat(iso).astimezone(ZoneInfo("Asia/Kolkata")), "blackouts": blackouts, "balance": ledger.balance(ctx, p.id), "payouts": payouts,
        "now": ctx.now, "utc": utc, "local": lambda b: utc(b.slot).astimezone(ZoneInfo(b.venue.tz)),
        "at_venue": lambda dt, venue_id: utc(dt).astimezone(ZoneInfo(ctx.s.get(VenueListing, venue_id).tz)),
    })


@router.post("/bookings/{booking_id}/{action}")
def decide(booking_id: str, action: str, request: Request, ctx: Ctx = CtxDep):
    p = _partner(request, ctx)
    if action in ("confirm", "decline"):
        bookings.venue_decides(ctx, p.id, booking_id, accept=action == "confirm")
    elif action == "no-show":
        bookings.no_show(ctx, p.id, booking_id)
    else:
        raise ApiError(404, "not-found", "Unknown action.")
    ctx.commit()
    return _back()


@router.post("/orders/{payment_id}/delivered")
def delivered(payment_id: str, request: Request, ctx: Ctx = CtxDep):
    p = _partner(request, ctx)
    payments.mark_delivered(ctx, p, payment_id)
    ctx.commit()
    return _back()


@router.get("/checkin/{qr_token}", response_class=HTMLResponse)
def checkin_page(qr_token: str, request: Request, ctx: Ctx = CtxDep):
    """What the venue's phone opens when it scans a guest's QR code."""
    p = _partner(request, ctx)
    b = ctx.s.scalars(select(Booking).where(Booking.qr_token == qr_token)).first()
    if not b or b.venue.partner_id != p.id:
        raise ApiError(404, "not-found", "This code isn't for your venue.")
    local = utc(b.slot).astimezone(ZoneInfo(b.venue.tz))
    return TEMPLATES.TemplateResponse(request, "partner_checkin.html", {"b": b, "local": local, "token": qr_token})


@router.post("/checkin/{qr_token}", response_class=HTMLResponse)
def checkin(qr_token: str, request: Request, ctx: Ctx = CtxDep):
    p = _partner(request, ctx)
    d = bookings.check_in(ctx, p.id, qr_token)
    ctx.commit()
    names = " & ".join(n for n in (ctx.s.get(Booking, d["id"]).names or {}).values() if n) or "Your guests"
    return TEMPLATES.TemplateResponse(request, "message.html", {
        "title": "Checked in ✓", "message": f"{names} are here. Enjoy having them!", "back": "/partner"})


@router.post("/blackouts")
def add_blackout(request: Request, venue_id: str = Form(...), day: str = Form(...), start: str = Form(...),
                 end: str = Form(...), reason: str = Form(""), ctx: Ctx = CtxDep):
    p = _partner(request, ctx)
    v = ctx.s.get(VenueListing, venue_id)
    if not v or v.partner_id != p.id:
        raise ApiError(404, "not-found", "No such venue.")
    try:
        d = datetime.fromisoformat(day).date()
        tz = ZoneInfo(v.tz)
        s_ = datetime.combine(d, time.fromisoformat(start), tz)
        e_ = datetime.combine(d, time.fromisoformat(end), tz)
    except ValueError as e:
        raise ApiError(400, "invalid", "Pick a day and a from/to time.") from e
    if e_ <= s_:
        raise ApiError(400, "invalid", "The end has to be after the start.")
    ctx.s.add(Blackout(venue_id=v.id, starts_at=utc(s_), ends_at=utc(e_), reason=reason.strip()[:120]))
    ctx.commit()
    return _back()


@router.post("/blackouts/{blackout_id}/delete")
def delete_blackout(blackout_id: str, request: Request, ctx: Ctx = CtxDep):
    p = _partner(request, ctx)
    b = ctx.s.get(Blackout, blackout_id)
    if b and ctx.s.get(VenueListing, b.venue_id).partner_id == p.id:
        ctx.s.delete(b)
        ctx.commit()
    return _back()
