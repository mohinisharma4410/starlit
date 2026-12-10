"""What the Starlit app calls. Every call needs the user's Firebase ID token."""
from __future__ import annotations

from datetime import date as date_cls

from fastapi import APIRouter, Request
from pydantic import BaseModel, Field

from ..errors import ApiError
from ..main import CtxDep
from ..models import VenueListing
from ..services import bookings, payments, places
from ..services.availability import availability
from ..services.context import Ctx

router = APIRouter(prefix="/v1")


def current_uid(request: Request) -> str:
    header = request.headers.get("authorization", "")
    if not header.lower().startswith("bearer "):
        raise ApiError(401, "unauthenticated", "Please sign in again.")
    return request.app.state.verify_token(header[7:].strip())


class DateRef(BaseModel):
    dateId: str = Field(min_length=1, max_length=80)


@router.get("/venues/{venue_id}/availability")
def venue_availability(venue_id: str, date: str, request: Request, ctx: Ctx = CtxDep):
    current_uid(request)
    venue = ctx.s.get(VenueListing, venue_id)
    if not venue or not venue.active or venue.partner.status != "active":
        return {"partner": False, "slots": []}
    try:
        day = date_cls.fromisoformat(date)
    except ValueError as e:
        raise ApiError(400, "invalid", "Use a date like 2026-12-12.") from e
    bookings.expire_holds(ctx)
    slots = availability(ctx.s, venue, day, ctx.now)
    ctx.commit()
    return {"partner": True, "depositPaise": venue.deposit_paise, "autoConfirm": venue.auto_confirm,
            "slots": [{"at": x["at"].isoformat(), "tablesLeft": x["tablesLeft"]} for x in slots]}


@router.post("/bookings")
def reserve(body: DateRef, request: Request, ctx: Ctx = CtxDep):
    uid = current_uid(request)
    bookings.expire_holds(ctx)
    out = bookings.reserve(ctx, uid, body.dateId)
    ctx.commit()
    return out


@router.get("/bookings/{booking_id}")
def get_booking(booking_id: str, request: Request, ctx: Ctx = CtxDep):
    return bookings.dto(ctx, bookings.get_for(ctx, current_uid(request), booking_id))


@router.post("/bookings/{booking_id}/cancel")
def cancel_booking(booking_id: str, request: Request, ctx: Ctx = CtxDep):
    out = bookings.cancel(ctx, current_uid(request), booking_id)
    ctx.commit()
    return out


@router.post("/gift-payments")
def pay_gift(body: DateRef, request: Request, ctx: Ctx = CtxDep):
    out = payments.start_gift(ctx, current_uid(request), body.dateId)
    ctx.commit()
    return out


@router.post("/gift-payments/refund")
def refund_gift(body: DateRef, request: Request, ctx: Ctx = CtxDep):
    out = payments.refund_gift(ctx, current_uid(request), body.dateId)
    ctx.commit()
    return out


@router.get("/places/search")
def search_places(q: str, request: Request, lat: float | None = None, lon: float | None = None, ctx: Ctx = CtxDep):
    current_uid(request)
    results = places.search(ctx, q, lat, lon)
    ctx.commit()
    return {"places": results}
