"""FastAPI app.

    uvicorn app.main:app --reload            # local (SQLite, fake payments)

Routes:
  /v1/...            the Starlit app (Firebase ID token in "Authorization: Bearer ...")
  /webhooks/razorpay payment events (signed)
  /admin/...         Starlit staff (HTTP basic auth)
  /partner/...       partner portal (magic link from the admin panel)
  /fakepay/...       test payment page when PAYMENTS=fake
"""
from __future__ import annotations

from datetime import datetime, timezone
from pathlib import Path
from typing import Callable, Iterator, Optional

from fastapi import Depends, FastAPI, Request
from fastapi.responses import HTMLResponse, JSONResponse
from fastapi.templating import Jinja2Templates
from starlette.middleware.sessions import SessionMiddleware

from .config import Settings
from .db import Base, make_engine, make_sessionmaker
from .errors import ApiError
from .services.bridge import Bridge, FirestoreBridge, NullBridge
from .services.context import Ctx
from .services.providers import FakeProvider, PaymentProvider, RazorpayProvider

TEMPLATES = Jinja2Templates(directory=str(Path(__file__).parent / "templates"))


def _rupees(paise: int | None) -> str:
    paise = int(paise or 0)
    sign = "-" if paise < 0 else ""
    r, p = divmod(abs(paise), 100)
    s = f"{r:,}"
    if r >= 1000:  # Indian grouping: 1,00,000
        head, tail = str(r)[:-3], str(r)[-3:]
        groups = []
        while len(head) > 2:
            groups.insert(0, head[-2:])
            head = head[:-2]
        s = ",".join(([head] if head else []) + groups) + "," + tail
    return f"{sign}₹{s}" + (f".{p:02d}" if p else "")


TEMPLATES.env.filters["rupees"] = _rupees


def firebase_verifier(project_id: str) -> Callable[[str], str]:
    def verify(token: str) -> str:
        import firebase_admin
        from firebase_admin import auth

        if not firebase_admin._apps:
            firebase_admin.initialize_app(options={"projectId": project_id} if project_id else None)
        try:
            return auth.verify_id_token(token)["uid"]
        except Exception as e:  # expired, revoked, wrong project...
            raise ApiError(401, "unauthenticated", "Please sign in again.") from e

    return verify


def create_app(
    settings: Optional[Settings] = None,
    *,
    sessions=None,
    provider: Optional[PaymentProvider] = None,
    bridge: Optional[Bridge] = None,
    verify_token: Optional[Callable[[str], str]] = None,
    clock: Callable[[], datetime] = lambda: datetime.now(timezone.utc),
) -> FastAPI:
    settings = settings or Settings()
    if sessions is None:
        engine = make_engine(settings.database_url)
        Base.metadata.create_all(engine)
        sessions = make_sessionmaker(engine)
    if provider is None:
        provider = (RazorpayProvider(settings.razorpay_key_id, settings.razorpay_key_secret)
                    if settings.payments == "razorpay" else FakeProvider(settings.public_base_url))
    if bridge is None:
        bridge = FirestoreBridge(settings.firebase_project) if settings.firestore_sync else NullBridge()

    app = FastAPI(title="Starlit partner API", version="0.8.0")
    app.add_middleware(SessionMiddleware, secret_key=settings.secret_key, session_cookie="starlit_partner",
                       https_only=settings.public_base_url.startswith("https"), same_site="lax", max_age=60 * 60 * 24 * 30)
    app.state.settings = settings
    app.state.sessions = sessions
    app.state.provider = provider
    app.state.bridge = bridge
    app.state.clock = clock
    app.state.verify_token = verify_token or firebase_verifier(settings.firebase_project)
    app.state.templates = TEMPLATES

    @app.exception_handler(ApiError)
    async def _api_error(request: Request, e: ApiError):
        if request.url.path.startswith(("/admin", "/partner", "/fakepay")):
            return TEMPLATES.TemplateResponse(request, "message.html", {"title": "Hmm", "message": e.message},
                                              status_code=e.status)
        return JSONResponse({"error": e.code, "message": e.message}, status_code=e.status)

    @app.get("/health")
    def health():
        return {"ok": True, "payments": settings.payments, "warnings": settings.problems()}

    @app.get("/paid", response_class=HTMLResponse)
    def paid(request: Request):
        return TEMPLATES.TemplateResponse(request, "message.html", {
            "title": "Payment received 💕", "message": "You can go back to Starlit now. It updates by itself."})

    from .routers import admin, api, fakepay, partner, webhooks

    app.include_router(api.router)
    app.include_router(webhooks.router)
    app.include_router(admin.router)
    app.include_router(partner.router)
    if settings.payments == "fake":
        app.include_router(fakepay.router)
    return app


def get_ctx(request: Request) -> Iterator[Ctx]:
    st = request.app.state
    s = st.sessions()
    try:
        yield Ctx(s=s, provider=st.provider, bridge=st.bridge, settings=st.settings, now=st.clock())
    except Exception:
        s.rollback()
        raise
    finally:
        s.close()


CtxDep = Depends(get_ctx)


def __getattr__(name):  # `uvicorn app.main:app` builds the app on first use
    if name == "app":
        global app
        app = create_app()
        return app
    raise AttributeError(name)
