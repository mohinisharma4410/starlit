"""Settings, all from environment variables (see backend/.env.example)."""
from __future__ import annotations

import os
from dataclasses import dataclass, field


def _env(name: str, default: str = "") -> str:
    return os.environ.get(name, default).strip()


@dataclass(frozen=True)
class Settings:
    database_url: str = field(default_factory=lambda: _env("DATABASE_URL", "sqlite:///./starlit_dev.db"))
    # "fake": no Razorpay account needed, payments happen on our own test page.
    # "razorpay": real Razorpay (test or live keys decide which).
    payments: str = field(default_factory=lambda: _env("PAYMENTS", "fake"))
    razorpay_key_id: str = field(default_factory=lambda: _env("RAZORPAY_KEY_ID"))
    razorpay_key_secret: str = field(default_factory=lambda: _env("RAZORPAY_KEY_SECRET"))
    razorpay_webhook_secret: str = field(default_factory=lambda: _env("RAZORPAY_WEBHOOK_SECRET", "dev-webhook-secret"))
    google_places_key: str = field(default_factory=lambda: _env("GOOGLE_PLACES_API_KEY"))
    admin_username: str = field(default_factory=lambda: _env("ADMIN_USERNAME", "admin"))
    admin_password: str = field(default_factory=lambda: _env("ADMIN_PASSWORD", "change-me"))
    secret_key: str = field(default_factory=lambda: _env("SECRET_KEY", "dev-secret-change-me"))
    public_base_url: str = field(default_factory=lambda: _env("PUBLIC_BASE_URL", "http://localhost:8000").rstrip("/"))
    firebase_project: str = field(default_factory=lambda: _env("FIREBASE_PROJECT_ID"))
    # Shared with the Cloud Functions (PARTNER_API_SECRET there) for /internal calls.
    internal_secret: str = field(default_factory=lambda: _env("INTERNAL_SECRET"))
    # Firestore status updates (Phase 8 webhooks -> Firestore). Off for local runs without Firebase.
    firestore_sync: bool = field(default_factory=lambda: _env("FIRESTORE_SYNC", "0") == "1")

    @property
    def is_production(self) -> bool:
        return self.payments == "razorpay" and self.razorpay_key_id.startswith("rzp_live_")

    def problems(self) -> list[str]:
        """Settings that would be unsafe in production."""
        out = []
        if self.admin_password in ("", "change-me"):
            out.append("ADMIN_PASSWORD is the default")
        if self.secret_key.startswith("dev-"):
            out.append("SECRET_KEY is the default")
        if self.payments == "razorpay" and not (self.razorpay_key_id and self.razorpay_key_secret):
            out.append("PAYMENTS=razorpay but RAZORPAY_KEY_ID / RAZORPAY_KEY_SECRET are missing")
        if not self.internal_secret:
            out.append("INTERNAL_SECRET is empty, so cancelled dates aren't refunded automatically")
        if self.payments == "razorpay" and self.razorpay_webhook_secret.startswith("dev-"):
            out.append("RAZORPAY_WEBHOOK_SECRET is the default")
        return out
