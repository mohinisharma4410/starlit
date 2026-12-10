"""The test payment page used when PAYMENTS=fake: no money moves, but the rest of
the flow (webhook, booking confirmed, Firestore updated, commission) is real."""
from __future__ import annotations

import uuid

from fastapi import APIRouter, Form, Request
from fastapi.responses import HTMLResponse
from sqlalchemy import select

from ..errors import ApiError
from ..main import TEMPLATES, CtxDep
from ..models import Payment
from ..services import payments
from ..services.context import Ctx

router = APIRouter()


def _payment(ctx: Ctx, link_id: str) -> Payment:
    p = ctx.s.scalars(select(Payment).where(Payment.provider_link_id == link_id)).first()
    if not p:
        raise ApiError(404, "not-found", "This payment link doesn't exist.")
    return p


@router.get("/fakepay/{link_id}", response_class=HTMLResponse)
def page(link_id: str, request: Request, ctx: Ctx = CtxDep):
    p = _payment(ctx, link_id)
    return TEMPLATES.TemplateResponse(request, "fakepay.html", {"p": p})


@router.post("/fakepay/{link_id}", response_class=HTMLResponse)
def act(link_id: str, request: Request, action: str = Form(...), ctx: Ctx = CtxDep):
    p = _payment(ctx, link_id)
    if p.status != "created":
        return TEMPLATES.TemplateResponse(request, "message.html", {"title": "Already done", "message": f"This payment is {p.status}."})
    if action == "pay":
        import json

        payments.handle_event(ctx, "fake", uuid.uuid4().hex, json.loads(payments.fake_paid_payload(p)))
        msg = ("Payment received 💕", "Test payment done. Go back to Starlit: it updates by itself.")
    else:
        payments.handle_event(ctx, "fake", uuid.uuid4().hex, {
            "event": "payment_link.cancelled", "payload": {"payment_link": {"entity": {"id": link_id}}}})
        msg = ("Payment cancelled", "Nothing was charged.")
    ctx.commit()
    return TEMPLATES.TemplateResponse(request, "message.html", {"title": msg[0], "message": msg[1]})
