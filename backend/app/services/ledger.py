"""Commission and payouts.

Each payment to a partner books a "sale" line: gross, Starlit's commission
(the partner's rate), and the partner's net. Each refund books a matching
negative line, in proportion. Payouts collect a partner's unpaid net.
"""
from __future__ import annotations

from sqlalchemy import select

from ..errors import ApiError
from ..models import LedgerEntry, Partner, Payment, Payout
from .context import Ctx


def commission_of(gross_paise: int, bps: int) -> int:
    """Rounded half up, to the paisa."""
    return (gross_paise * bps + 5000) // 10000


def record_sale(ctx: Ctx, payment: Payment, partner: Partner, gross: int, booking_id: str | None = None) -> LedgerEntry:
    c = commission_of(gross, partner.commission_bps)
    e = LedgerEntry(partner_id=partner.id, payment_id=payment.id, booking_id=booking_id, kind="sale",
                    gross_paise=gross, commission_paise=c, net_paise=gross - c, created_at=ctx.now)
    ctx.s.add(e)
    return e


def record_refund(ctx: Ctx, payment: Payment, refunded: int) -> list[LedgerEntry]:
    """Reverse `refunded` paise of `payment`, spread over its sale lines in proportion."""
    sales = ctx.s.scalars(select(LedgerEntry).where(LedgerEntry.payment_id == payment.id,
                                                    LedgerEntry.kind == "sale")).all()
    out = []
    for sale in sales:
        gross = -(refunded * sale.gross_paise // payment.amount_paise) if payment.amount_paise else 0
        if not gross:
            continue
        commission = -((-gross) * sale.commission_paise // sale.gross_paise) if sale.gross_paise else 0
        e = LedgerEntry(partner_id=sale.partner_id, payment_id=payment.id, booking_id=sale.booking_id,
                        kind="refund", gross_paise=gross, commission_paise=commission,
                        net_paise=gross - commission, created_at=ctx.now)
        ctx.s.add(e)
        out.append(e)
    return out


def balance(ctx: Ctx, partner_id: str) -> dict:
    rows = ctx.s.scalars(select(LedgerEntry).where(LedgerEntry.partner_id == partner_id)).all()
    unpaid = [r for r in rows if r.payout_id is None]
    return {
        "grossPaise": sum(r.gross_paise for r in rows),
        "commissionPaise": sum(r.commission_paise for r in rows),
        "netPaise": sum(r.net_paise for r in rows),
        "unpaidPaise": sum(r.net_paise for r in unpaid),
        "entries": len(rows),
    }


def create_payout(ctx: Ctx, partner_id: str) -> Payout:
    if not ctx.s.get(Partner, partner_id):
        raise ApiError(404, "not-found", "No such partner.")
    unpaid = ctx.s.scalars(select(LedgerEntry).where(LedgerEntry.partner_id == partner_id,
                                                     LedgerEntry.payout_id.is_(None))).all()
    amount = sum(e.net_paise for e in unpaid)
    if amount <= 0:
        raise ApiError(409, "nothing-to-pay", "Nothing to pay out yet.")
    p = Payout(partner_id=partner_id, amount_paise=amount, created_at=ctx.now)
    ctx.s.add(p)
    ctx.s.flush()
    for e in unpaid:
        e.payout_id = p.id
    return p


def mark_paid(ctx: Ctx, payout_id: str, reference: str) -> Payout:
    p = ctx.s.get(Payout, payout_id)
    if not p:
        raise ApiError(404, "not-found", "No such payout.")
    if not reference.strip():
        raise ApiError(400, "invalid", "Add the bank transfer reference.")
    p.status, p.reference, p.paid_at = "paid", reference.strip()[:120], ctx.now
    return p
