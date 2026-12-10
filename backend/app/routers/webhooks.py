"""Razorpay → FastAPI (→ Firestore through the bridge)."""
from __future__ import annotations

import hashlib
import hmac
import json
import logging

from fastapi import APIRouter, Request
from fastapi.responses import JSONResponse

from ..main import CtxDep
from ..services import bookings, payments
from ..services.context import Ctx
from ..services.providers import verify_signature

router = APIRouter()
log = logging.getLogger("starlit.webhooks")


@router.post("/webhooks/razorpay")
async def razorpay(request: Request, ctx: Ctx = CtxDep):
    body = await request.body()
    if not verify_signature(body, request.headers.get("x-razorpay-signature"), ctx.settings.razorpay_webhook_secret):
        return JSONResponse({"error": "bad-signature"}, status_code=400)
    try:
        payload = json.loads(body)
    except ValueError:
        return JSONResponse({"error": "bad-json"}, status_code=400)
    event_id = request.headers.get("x-razorpay-event-id") or hashlib.sha256(body).hexdigest()[:40]
    result = payments.handle_event(ctx, "razorpay", event_id, payload)
    ctx.commit()
    log.info("razorpay %s %s -> %s", payload.get("event"), event_id, result)
    return {"ok": True, "result": result}


@router.post("/internal/dates/{date_id}/cancelled")
def date_cancelled(date_id: str, request: Request, ctx: Ctx = CtxDep):
    """From the Cloud Functions (partners_link.py) when a date is called off."""
    secret = ctx.settings.internal_secret
    given = request.headers.get("x-internal-secret", "")
    if not secret or not hmac.compare_digest(given.encode(), secret.encode()):
        return JSONResponse({"error": "forbidden"}, status_code=403)
    out = bookings.date_called_off(ctx, date_id)
    ctx.commit()
    return {"ok": True, **out}
