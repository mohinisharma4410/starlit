"""Payments: table deposits and flowers & chocolates orders, through payment
links (Razorpay, or the fake provider locally); webhooks; refunds; commission."""
from __future__ import annotations

import json
from typing import TYPE_CHECKING

from sqlalchemy import select

from ..errors import ApiError
from ..models import Booking, Partner, Payment, Refund, VenueListing, WebhookEvent
from . import ledger
from .context import Ctx
from .providers import link_expiry

if TYPE_CHECKING:
    pass

GIFT_LINK_MINUTES = 30


def _link(ctx: Ctx, payment: Payment, description: str, minutes: int, notes: dict) -> None:
    r = ctx.provider.create_link(
        amount_paise=payment.amount_paise, reference=payment.id, description=description,
        expire_at=link_expiry(ctx.now, minutes), callback_url=f"{ctx.settings.public_base_url}/paid",
        notes={**notes, "paymentId": payment.id},
    )
    payment.provider, payment.provider_link_id, payment.pay_url = ctx.provider.name, r.link_id, r.url


# ----------------------------------------------------------------- deposits
def start_deposit(ctx: Ctx, b: Booking, venue: VenueListing) -> Payment:
    p = Payment(purpose="deposit", booking_id=b.id, amount_paise=b.deposit_paise, created_by=b.created_by,
                created_at=ctx.now)
    ctx.s.add(p)
    ctx.s.flush()
    from .availability import HOLD_MINUTES

    _link(ctx, p, f"Table deposit, {venue.name} (credited to your bill)", HOLD_MINUTES, {"bookingId": b.id})
    return p


def refund_deposit(ctx: Ctx, b: Booking, amount: int, reason: str) -> Refund | None:
    from .bookings import deposit_payment

    p = deposit_payment(ctx, b)
    return refund(ctx, p, amount, reason) if p else None


def refund(ctx: Ctx, p: Payment, amount: int, reason: str) -> Refund | None:
    amount = min(amount, p.amount_paise - p.refunded_paise)
    if p.status != "paid" or amount <= 0 or not p.provider_payment_id:
        return None
    r = ctx.provider.refund(payment_id=p.provider_payment_id, amount_paise=amount, notes={"reason": reason[:100]})
    rf = Refund(payment_id=p.id, amount_paise=amount, reason=reason, provider_refund_id=r.refund_id,
                status=r.status, created_at=ctx.now)
    ctx.s.add(rf)
    p.refunded_paise += amount
    ledger.record_refund(ctx, p, amount)
    return rf


# -------------------------------------------------------------------- gifts
def _gift_dto(p: Payment) -> dict:
    out = {"paymentId": p.id, "status": "pending" if p.status == "created" else p.status,
           "amountPaise": p.amount_paise, "refundedPaise": p.refunded_paise}
    vendors = {line["vendor"] for line in p.lines or [] if line.get("vendor")}
    if vendors and all((p.fulfilment or {}).get(v) == "delivered" for v in vendors):
        out["delivered"] = True
    if p.status == "created":
        out["payUrl"] = p.pay_url
    return out


def start_gift(ctx: Ctx, uid: str, date_id: str) -> dict:
    """A payment link for the caller's flowers & chocolates order for a date."""
    order = ctx.bridge.get_order(uid, date_id) if date_id else None
    if not order or not order.get("items"):
        raise ApiError(404, "not-found", "There's no surprise to pay for.")
    if order.get("status") == "cancelled":
        raise ApiError(409, "cancelled", "That surprise was cancelled.")
    ref = f"{uid}/{date_id}"
    total = int(order.get("total") or 0) * 100
    existing = ctx.s.scalars(select(Payment).where(Payment.order_ref == ref).order_by(Payment.created_at.desc())).all()
    if any(p.status == "paid" for p in existing):
        paid = next(p for p in existing if p.status == "paid")
        if paid.amount_paise == total:
            return _gift_dto(paid)
        raise ApiError(409, "already-paid", "This surprise is already paid for. Changes after paying aren't possible yet.")
    live = next((p for p in existing if p.status == "created" and p.amount_paise == total), None)
    if live:
        return _gift_dto(live)

    vendors = ctx.bridge.shop_vendors()
    lines: dict[str, int] = {}
    items = []
    for item in order["items"]:
        vendor = vendors.get(item.get("itemId"), "")
        lines[vendor] = lines.get(vendor, 0) + int(item.get("price") or 0) * int(item.get("qty") or 0) * 100
        items.append({"vendor": vendor, "name": item.get("name", ""), "qty": int(item.get("qty") or 0)})
    p = Payment(purpose="gift", order_ref=ref, amount_paise=total, created_by=uid, created_at=ctx.now,
                lines=[{"vendor": v, "paise": a} for v, a in sorted(lines.items())],
                details=_delivery(ctx, uid, date_id, order, items))
    ctx.s.add(p)
    ctx.s.flush()
    _link(ctx, p, "Flowers & chocolates for your date", GIFT_LINK_MINUTES, {"orderRef": ref})
    d = _gift_dto(p)
    ctx.later(lambda: ctx.bridge.gift_payment_changed(uid, date_id, d))
    return d


def _delivery(ctx: Ctx, uid: str, date_id: str, order: dict, items: list[dict]) -> dict:
    """What the florist / chocolatier needs: what, for whom, where and when."""
    d = ctx.bridge.get_date(date_id) or {}
    people = d.get("people") or {}
    recipient = next((u for u in d.get("users") or [] if u != uid), "")
    venue = d.get("venue") or {}
    slot = d.get("slot")
    return {
        "items": items, "note": (order.get("note") or "")[:120],
        "from": (people.get(uid) or {}).get("name", ""), "for": (people.get(recipient) or {}).get("name", ""),
        "venue": venue.get("name") or d.get("venueId", ""), "address": venue.get("address") or venue.get("area") or "",
        "deliverAt": slot.isoformat() if hasattr(slot, "isoformat") else None,
    }


def mark_delivered(ctx: Ctx, partner, payment_id: str) -> None:
    p = ctx.s.get(Payment, payment_id)
    if not p or p.purpose != "gift" or p.status != "paid" or not partner.vendor_key:
        raise ApiError(404, "not-found", "No such order.")
    if partner.vendor_key not in {line["vendor"] for line in p.lines or []}:
        raise ApiError(404, "not-found", "No such order.")
    p.fulfilment = {**(p.fulfilment or {}), partner.vendor_key: "delivered"}
    uid, date_id = (p.order_ref or "/").split("/", 1)
    d = _gift_dto(p)
    ctx.later(lambda: ctx.bridge.gift_payment_changed(uid, date_id, d))


def refund_gift(ctx: Ctx, uid: str, date_id: str) -> dict:
    """Give the money back for a surprise that was cancelled (e.g. the date was called off)."""
    order = ctx.bridge.get_order(uid, date_id)
    if not order or order.get("status") != "cancelled":
        raise ApiError(409, "not-cancelled", "Only cancelled surprises are refunded.")
    p = ctx.s.scalars(select(Payment).where(Payment.order_ref == f"{uid}/{date_id}", Payment.status == "paid")).first()
    if not p:
        raise ApiError(404, "not-found", "Nothing was paid for this surprise.")
    refund(ctx, p, p.amount_paise - p.refunded_paise, "surprise cancelled")
    d = _gift_dto(p)
    ctx.later(lambda: ctx.bridge.gift_payment_changed(uid, date_id, d))
    return d


# ------------------------------------------------------------------ webhooks
def _paid(ctx: Ctx, p: Payment, provider_payment_id: str) -> None:
    if p.status == "paid":
        return
    p.status, p.provider_payment_id, p.paid_at = "paid", provider_payment_id, ctx.now
    if p.purpose == "deposit" and p.booking_id:
        b = ctx.s.get(Booking, p.booking_id)
        venue = ctx.s.get(VenueListing, b.venue_id)
        ledger.record_sale(ctx, p, venue.partner, p.amount_paise, booking_id=b.id)
        from .bookings import deposit_paid

        deposit_paid(ctx, b)
    elif p.purpose == "gift":
        for line in p.lines or []:
            partner = ctx.s.scalars(select(Partner).where(Partner.vendor_key == line["vendor"],
                                                          Partner.status == "active")).first()
            if partner and line["paise"] > 0:
                ledger.record_sale(ctx, p, partner, line["paise"])
        uid, date_id = (p.order_ref or "/").split("/", 1)
        d = _gift_dto(p)
        ctx.later(lambda: ctx.bridge.gift_payment_changed(uid, date_id, d))


def handle_event(ctx: Ctx, provider: str, event_id: str, payload: dict) -> str:
    """Apply one provider event, once. Returns what happened (for logs)."""
    event = payload.get("event", "")
    if ctx.s.scalars(select(WebhookEvent).where(WebhookEvent.provider == provider,
                                                WebhookEvent.event_id == event_id)).first():
        return "duplicate"
    ctx.s.add(WebhookEvent(provider=provider, event_id=event_id, event=event[:60], received_at=ctx.now))
    body = payload.get("payload") or {}
    link = ((body.get("payment_link") or {}).get("entity") or {})
    pay = ((body.get("payment") or {}).get("entity") or {})
    refund_e = ((body.get("refund") or {}).get("entity") or {})

    if event == "payment_link.paid":
        p = ctx.s.scalars(select(Payment).where(Payment.provider_link_id == link.get("id"))).first()
        if not p:
            return "unknown link"
        if int(link.get("amount_paid") or pay.get("amount") or 0) < p.amount_paise:
            return "underpaid"
        _paid(ctx, p, pay.get("id") or "")
        return "paid"
    if event in ("payment_link.expired", "payment_link.cancelled"):
        p = ctx.s.scalars(select(Payment).where(Payment.provider_link_id == link.get("id"))).first()
        if p and p.status == "created":
            p.status = "cancelled"
            if p.booking_id:
                b = ctx.s.get(Booking, p.booking_id)
                if b.status == "held":
                    b.status = "expired"
                    from .bookings import _sync

                    _sync(ctx, b)
        return "closed"
    if event in ("refund.processed", "refund.failed"):
        r = ctx.s.scalars(select(Refund).where(Refund.provider_refund_id == refund_e.get("id"))).first()
        if r:
            r.status = "processed" if event == "refund.processed" else "failed"
        return r.status if r else "unknown refund"
    return "ignored"


def fake_paid_payload(p: Payment) -> bytes:
    """What Razorpay would send when a payment link is paid (for the fake provider)."""
    return json.dumps({
        "event": "payment_link.paid",
        "payload": {
            "payment_link": {"entity": {"id": p.provider_link_id, "amount_paid": p.amount_paise,
                                        "reference_id": p.id, "status": "paid"}},
            "payment": {"entity": {"id": f"fake_pay_{p.id[:12]}", "amount": p.amount_paise, "status": "captured"}},
        },
    }).encode()
