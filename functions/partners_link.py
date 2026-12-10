"""Tells the partner backend (backend/, Phase 8) when a date is called off, so it
can release the table and refund what was paid. Off unless PARTNER_API_URL and
PARTNER_API_SECRET are set. Never blocks or fails the date change itself."""
from __future__ import annotations

import logging
import os
import urllib.request

log = logging.getLogger(__name__)


def _post(url: str, secret: str) -> None:
    req = urllib.request.Request(url, data=b"{}", method="POST",
                                 headers={"X-Internal-Secret": secret, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=8) as r:  # noqa: S310 (our own backend URL from config)
        r.read()


def notify_date_cancelled(date_id: str, post=_post) -> bool:
    url, secret = os.environ.get("PARTNER_API_URL", "").rstrip("/"), os.environ.get("PARTNER_API_SECRET", "")
    if not url or not secret:
        return False
    try:
        post(f"{url}/internal/dates/{date_id}/cancelled", secret)
        return True
    except Exception as e:  # the backend retries nothing; the admin panel can refund by hand
        log.warning("partner backend not told about cancelled date %s: %s", date_id, e)
        return False
