"""Payment providers: Razorpay (Payment Links + Refunds), and a fake one for
local runs and tests that behaves the same way through our own test page.

Razorpay docs: Payment Links API (/v1/payment_links), Refunds
(/v1/payments/{id}/refund), webhooks signed with HMAC-SHA256 of the raw body.
"""
from __future__ import annotations

import hashlib
import hmac
import itertools
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Protocol

import httpx


@dataclass
class LinkResult:
    link_id: str
    url: str


@dataclass
class RefundResult:
    refund_id: str
    status: str  # pending | processed


class PaymentProvider(Protocol):
    name: str

    def create_link(self, *, amount_paise: int, reference: str, description: str, expire_at: datetime,
                    callback_url: str, notes: dict) -> LinkResult: ...

    def refund(self, *, payment_id: str, amount_paise: int, notes: dict) -> RefundResult: ...


def sign(body: bytes, secret: str) -> str:
    return hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()


def verify_signature(body: bytes, signature: str | None, secret: str) -> bool:
    return bool(signature) and hmac.compare_digest(sign(body, secret), signature)


class RazorpayProvider:
    name = "razorpay"
    base = "https://api.razorpay.com/v1"

    def __init__(self, key_id: str, key_secret: str, client: httpx.Client | None = None):
        self._auth = (key_id, key_secret)
        self._http = client or httpx.Client(timeout=15)

    def create_link(self, *, amount_paise, reference, description, expire_at, callback_url, notes):
        r = self._http.post(f"{self.base}/payment_links", auth=self._auth, json={
            "amount": amount_paise, "currency": "INR", "accept_partial": False,
            "reference_id": reference[:40], "description": description[:2048],
            "expire_by": int(expire_at.timestamp()), "notify": {"sms": False, "email": False},
            "reminder_enable": False, "callback_url": callback_url, "callback_method": "get", "notes": notes,
        })
        r.raise_for_status()
        data = r.json()
        return LinkResult(link_id=data["id"], url=data["short_url"])

    def refund(self, *, payment_id, amount_paise, notes):
        r = self._http.post(f"{self.base}/payments/{payment_id}/refund", auth=self._auth,
                            json={"amount": amount_paise, "speed": "normal", "notes": notes})
        r.raise_for_status()
        data = r.json()
        return RefundResult(refund_id=data["id"], status="processed" if data.get("status") == "processed" else "pending")


class FakeProvider:
    """No real money. The payment "page" is /fakepay/{link_id} on this server."""
    name = "fake"
    _seq = itertools.count(1)

    def __init__(self, public_base_url: str):
        self._base = public_base_url

    def create_link(self, *, amount_paise, reference, description, expire_at, callback_url, notes):
        link_id = f"fake_plink_{next(self._seq)}_{reference[:12]}"
        return LinkResult(link_id=link_id, url=f"{self._base}/fakepay/{link_id}")

    def refund(self, *, payment_id, amount_paise, notes):
        return RefundResult(refund_id=f"fake_rfnd_{next(self._seq)}", status="processed")


def link_expiry(now: datetime, minutes: int) -> datetime:
    """Razorpay needs a link to live at least 15 minutes."""
    return now + timedelta(minutes=max(16, minutes))
