"""Starlit staff: onboard partners and their venues, see bookings and payments,
track commission, and record payouts. HTTP basic auth (ADMIN_USERNAME / ADMIN_PASSWORD)."""
from __future__ import annotations

import hashlib
import secrets
from urllib.parse import urlparse

from fastapi import APIRouter, Depends, Form, Request
from fastapi.responses import HTMLResponse, RedirectResponse
from fastapi.security import HTTPBasic, HTTPBasicCredentials
from sqlalchemy import func, select

from ..errors import ApiError
from ..main import TEMPLATES, CtxDep
from ..models import Booking, LedgerEntry, Partner, Payment, Payout, VenueListing
from ..services import bookings, ledger, payments
from ..services.context import Ctx

basic = HTTPBasic(realm="Starlit admin")


def admin(request: Request, creds: HTTPBasicCredentials = Depends(basic)) -> str:
    s = request.app.state.settings
    ok_user = secrets.compare_digest(creds.username.encode(), s.admin_username.encode())
    ok_pass = secrets.compare_digest(creds.password.encode(), s.admin_password.encode())
    if not (ok_user and ok_pass):
        from fastapi import HTTPException

        raise HTTPException(401, "Wrong username or password", headers={"WWW-Authenticate": "Basic"})
    if request.method == "POST":
        same_site(request)
    return creds.username


def same_site(request: Request) -> None:
    """Refuse form posts from other sites (browsers send basic auth along with them)."""
    origin = request.headers.get("origin") or request.headers.get("referer")
    if origin and urlparse(origin).netloc != request.url.netloc:
        raise ApiError(403, "cross-site", "That form came from another site.")


router = APIRouter(prefix="/admin", dependencies=[Depends(admin)])
KINDS = ("venue", "florist", "chocolatier")


def _page(request: Request, name: str, **ctx):
    return TEMPLATES.TemplateResponse(request, name, ctx)


def _back(url: str) -> RedirectResponse:
    return RedirectResponse(url, status_code=303)


@router.get("", response_class=HTMLResponse)
def dashboard(request: Request, ctx: Ctx = CtxDep):
    s = ctx.s
    paid = s.scalar(select(func.coalesce(func.sum(Payment.amount_paise), 0)).where(Payment.status == "paid")) or 0
    refunded = s.scalar(select(func.coalesce(func.sum(Payment.refunded_paise), 0))) or 0
    commission = s.scalar(select(func.coalesce(func.sum(LedgerEntry.commission_paise), 0))) or 0
    counts = dict(s.execute(select(Booking.status, func.count()).group_by(Booking.status)).all())
    partners = dict(s.execute(select(Partner.status, func.count()).group_by(Partner.status)).all())
    return _page(request, "admin_dashboard.html", paid=paid, refunded=refunded, commission=commission,
                 counts=counts, partners=partners, warnings=ctx.settings.problems())


@router.get("/partners", response_class=HTMLResponse)
def partners_page(request: Request, ctx: Ctx = CtxDep):
    rows = ctx.s.scalars(select(Partner).order_by(Partner.created_at.desc())).all()
    return _page(request, "admin_partners.html", partners=rows, kinds=KINDS)


@router.post("/partners")
def create_partner(kind: str = Form(...), name: str = Form(...), email: str = Form(""), phone: str = Form(""),
                   commission_pct: float = Form(15), vendor_key: str = Form(""), ctx: Ctx = CtxDep):
    if kind not in KINDS or not name.strip():
        raise ApiError(400, "invalid", "Pick a kind and give the partner a name.")
    p = Partner(kind=kind, name=name.strip()[:120], email=email.strip()[:200], phone=phone.strip()[:20],
                commission_bps=_bps(commission_pct), vendor_key=vendor_key.strip() or None)
    ctx.s.add(p)
    ctx.commit()
    return _back(f"/admin/partners/{p.id}")


def _bps(pct: float) -> int:
    if not 0 <= pct <= 50:
        raise ApiError(400, "invalid", "Commission must be between 0% and 50%.")
    return round(pct * 100)


def _partner(ctx: Ctx, pid: str) -> Partner:
    p = ctx.s.get(Partner, pid)
    if not p:
        raise ApiError(404, "not-found", "No such partner.")
    return p


@router.get("/partners/{pid}", response_class=HTMLResponse)
def partner_page(pid: str, request: Request, ctx: Ctx = CtxDep):
    p = _partner(ctx, pid)
    entries = ctx.s.scalars(select(LedgerEntry).where(LedgerEntry.partner_id == pid)
                            .order_by(LedgerEntry.created_at.desc()).limit(50)).all()
    payouts = ctx.s.scalars(select(Payout).where(Payout.partner_id == pid).order_by(Payout.created_at.desc())).all()
    link = request.session.pop("new_portal_link", None)
    return _page(request, "admin_partner.html", p=p, venues=p.venues, entries=entries, payouts=payouts,
                 balance=ledger.balance(ctx, pid), portal_link=link)


@router.post("/partners/{pid}")
def update_partner(pid: str, status: str = Form(...), commission_pct: float = Form(...), vendor_key: str = Form(""),
                   ctx: Ctx = CtxDep):
    p = _partner(ctx, pid)
    if status not in ("pending", "active", "suspended"):
        raise ApiError(400, "invalid", "Unknown status.")
    p.status, p.commission_bps, p.vendor_key = status, _bps(commission_pct), vendor_key.strip() or None
    for v in p.venues:
        _sync_venue(ctx, v)
    ctx.commit()
    return _back(f"/admin/partners/{pid}")


def _sync_venue(ctx: Ctx, v: VenueListing) -> None:
    d = {"id": v.id, "active": bool(v.active and v.partner.status == "active"), "depositPaise": v.deposit_paise,
         "autoConfirm": v.auto_confirm}
    ctx.later(lambda: ctx.bridge.partner_venue_changed(d))


@router.post("/partners/{pid}/venues")
def save_venue(pid: str, venue_id: str = Form(...), name: str = Form(...), area: str = Form(""),
               opens: str = Form("09:00"), closes: str = Form("22:00"), closed_on: str = Form(""),
               tables_per_slot: int = Form(2), deposit_rupees: int = Form(500), auto_confirm: str = Form(""),
               active: str = Form("on"), ctx: Ctx = CtxDep):
    p = _partner(ctx, pid)
    if p.kind != "venue":
        raise ApiError(400, "invalid", "Only venue partners have tables.")
    try:
        days = sorted({int(x) for x in closed_on.replace(" ", "").split(",") if x})
        assert all(1 <= d <= 7 for d in days)
        for t in (opens, closes):
            h, m = t.split(":")
            assert 0 <= int(h) < 24 and m in ("00", "30")
    except (ValueError, AssertionError) as e:
        raise ApiError(400, "invalid", "Hours look like 09:00 or 22:30; closed days like 1,7 (Monday = 1).") from e
    if not 0 <= tables_per_slot <= 50 or not 0 <= deposit_rupees <= 5000:
        raise ApiError(400, "invalid", "Tables 0–50 per slot, deposit ₹0–₹5,000.")
    v = ctx.s.get(VenueListing, venue_id.strip())
    if v and v.partner_id != pid:
        raise ApiError(409, "taken", "That venue belongs to another partner.")
    if not v:
        v = VenueListing(id=venue_id.strip()[:80], partner_id=pid, name=name)
        ctx.s.add(v)
    v.name, v.area, v.opens, v.closes, v.closed_on = name.strip()[:120], area.strip()[:80], opens, closes, days
    v.tables_per_slot, v.deposit_paise = tables_per_slot, deposit_rupees * 100
    v.auto_confirm, v.active = bool(auto_confirm), bool(active)
    ctx.s.flush()
    _sync_venue(ctx, v)
    ctx.commit()
    return _back(f"/admin/partners/{pid}")


@router.post("/partners/{pid}/portal-link")
def portal_link(pid: str, request: Request, ctx: Ctx = CtxDep):
    """A fresh sign-in link for the partner portal. Shown once; the old one stops working."""
    p = _partner(ctx, pid)
    token = secrets.token_urlsafe(32)
    p.portal_token_hash = hashlib.sha256(token.encode()).hexdigest()
    ctx.commit()
    request.session["new_portal_link"] = f"{ctx.settings.public_base_url}/partner/login/{token}"
    return _back(f"/admin/partners/{pid}")


@router.post("/partners/{pid}/payouts")
def new_payout(pid: str, ctx: Ctx = CtxDep):
    ledger.create_payout(ctx, pid)
    ctx.commit()
    return _back(f"/admin/partners/{pid}")


@router.post("/payouts/{payout_id}/paid")
def payout_paid(payout_id: str, reference: str = Form(...), ctx: Ctx = CtxDep):
    p = ledger.mark_paid(ctx, payout_id, reference)
    ctx.commit()
    return _back(f"/admin/partners/{p.partner_id}")


@router.get("/bookings", response_class=HTMLResponse)
def bookings_page(request: Request, ctx: Ctx = CtxDep):
    rows = ctx.s.scalars(select(Booking).order_by(Booking.slot.desc()).limit(200)).all()
    return _page(request, "admin_bookings.html", bookings=rows)


@router.get("/payments", response_class=HTMLResponse)
def payments_page(request: Request, ctx: Ctx = CtxDep):
    rows = ctx.s.scalars(select(Payment).order_by(Payment.created_at.desc()).limit(200)).all()
    return _page(request, "admin_payments.html", payments=rows)


@router.post("/payments/{payment_id}/refund")
def admin_refund(payment_id: str, rupees: int = Form(...), reason: str = Form("refund by Starlit"), ctx: Ctx = CtxDep):
    p = ctx.s.get(Payment, payment_id)
    if not p or p.status != "paid":
        raise ApiError(409, "not-paid", "Only paid payments can be refunded.")
    if payments.refund(ctx, p, rupees * 100, reason) is None:
        raise ApiError(409, "nothing", "Nothing left to refund.")
    ctx.commit()
    return _back("/admin/payments")


@router.post("/expire-holds")
def expire(ctx: Ctx = CtxDep):
    bookings.expire_holds(ctx)
    ctx.commit()
    return _back("/admin/bookings")


# ------------------------------------------------------- trust & safety (Phase 9)
@router.get("/safety", response_class=HTMLResponse)
def safety_page(request: Request, ctx: Ctx = CtxDep):
    return _page(request, "admin_safety.html", verifications=ctx.bridge.pending_verifications(),
                 reports=ctx.bridge.open_reports(), firestore=ctx.settings.firestore_sync)


@router.post("/safety/verifications/{uid}")
def review_selfie(uid: str, decision: str = Form(...), reason: str = Form(""), user: str = Depends(admin),
                  ctx: Ctx = CtxDep):
    if decision not in ("approve", "reject"):
        raise ApiError(400, "invalid", "Approve or reject.")
    ctx.bridge.review_verification(uid, decision == "approve", reason.strip(), user, ctx.now)
    return _back("/admin/safety")


@router.post("/safety/reports/{report_id}")
def resolve(report_id: str, action: str = Form(...), note: str = Form(""), user: str = Depends(admin),
            ctx: Ctx = CtxDep):
    from ..services.bridge import REPORT_ACTIONS

    if action not in REPORT_ACTIONS:
        raise ApiError(400, "invalid", "Unknown action.")
    ctx.bridge.resolve_report(report_id, action, note.strip(), user, ctx.now)
    return _back("/admin/safety")


# ----------------------------------------------------------------- beta (Phase 10)
@router.get("/beta", response_class=HTMLResponse)
def beta_page(request: Request, kind: str = "", ctx: Ctx = CtxDep):
    feedback = ctx.bridge.beta_feedback()
    if kind:
        feedback = [f for f in feedback if f.get("kind") == kind]
    return _page(request, "admin_beta.html", feedback=feedback, errors=ctx.bridge.client_errors(),
                 config=ctx.bridge.get_app_config(), kind=kind, firestore=ctx.settings.firestore_sync)


@router.post("/beta/feedback/{feedback_id}")
def feedback_status(feedback_id: str, status: str = Form(...), user: str = Depends(admin), ctx: Ctx = CtxDep):
    from ..services.bridge import FEEDBACK_STATUSES

    if status not in FEEDBACK_STATUSES:
        raise ApiError(400, "invalid", "Unknown status.")
    ctx.bridge.set_feedback_status(feedback_id, status)
    return _back("/admin/beta")


@router.post("/beta/errors/{error_id}")
def error_status(error_id: str, status: str = Form(...), user: str = Depends(admin), ctx: Ctx = CtxDep):
    from ..services.bridge import ERROR_STATUSES

    if status not in ERROR_STATUSES:
        raise ApiError(400, "invalid", "Unknown status.")
    ctx.bridge.set_error_status(error_id, status)
    return _back("/admin/beta")


@router.post("/beta/app-config")
def app_config(min_build: int = Form(...), latest_build: int = Form(...), message: str = Form(""),
               android_url: str = Form(""), ios_url: str = Form(""), user: str = Depends(admin), ctx: Ctx = CtxDep):
    if not 0 <= min_build <= latest_build:
        raise ApiError(400, "invalid", "Minimum build must be between 0 and the latest build.")
    for url in (android_url, ios_url):
        if url and not url.startswith("https://"):
            raise ApiError(400, "invalid", "Store links must start with https://")
    ctx.bridge.set_app_config({"minBuild": min_build, "latestBuild": latest_build, "message": message.strip()[:200],
                               "androidUrl": android_url.strip(), "iosUrl": ios_url.strip()})
    return _back("/admin/beta")
