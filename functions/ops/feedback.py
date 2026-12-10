"""In-app feedback and crash/error reports from beta testers.

Feedback goes to feedback/{id}; errors are grouped by a fingerprint into
clientErrors/{fingerprint} with a running count, so a crash that hits 200
testers is one row with count 200, not 200 rows.
"""
from __future__ import annotations

import hashlib
import re
from datetime import timedelta

from matching.feed import MatchingError

KINDS = ("bug", "idea", "love", "other")
MAX_FEEDBACK_PER_DAY = 10
MAX_TEXT = 2000
MAX_MESSAGE = 500
MAX_STACK = 4000
PLATFORMS = ("android", "ios", "web", "other")


def _build(data: dict) -> int:
    b = data.get("appBuild")
    if isinstance(b, bool) or not isinstance(b, int) or not 0 <= b < 1_000_000:
        raise MatchingError("invalid-argument", "appBuild is required")
    return b


def _platform(data: dict) -> str:
    p = data.get("platform")
    return p if p in PLATFORMS else "other"


def handle_send_feedback(store, uid: str, data, now) -> dict:
    if not isinstance(data, dict):
        raise MatchingError("invalid-argument", "Bad request")
    text = data.get("text")
    if not isinstance(text, str) or not text.strip():
        raise MatchingError("invalid-argument", "Please write a few words.")
    if len(text) > MAX_TEXT:
        raise MatchingError("invalid-argument", f"Please keep it under {MAX_TEXT} characters.")
    kind = data.get("kind") if data.get("kind") in KINDS else "other"
    if store.feedback_count_since(uid, now - timedelta(days=1)) >= MAX_FEEDBACK_PER_DAY:
        raise MatchingError("resource-exhausted", "Thanks! That's plenty for today. Please send more tomorrow.")
    screen = data.get("screen")
    profile = store.get_profile(uid) or {}
    store.add_feedback({
        "uid": uid, "name": profile.get("name", ""), "kind": kind, "text": text.strip(),
        "screen": screen[:60] if isinstance(screen, str) else "",
        "appBuild": _build(data), "platform": _platform(data),
        "status": "new", "createdAt": now,
    })
    return {"ok": True}


_NUMBERS = re.compile(r"0x[0-9a-f]+|\b\d+\b", re.I)


def fingerprint(message: str, stack: str) -> str:
    """Same bug, same id: numbers/addresses dropped, first 5 stack frames kept."""
    frames = [ln.strip() for ln in stack.splitlines() if ln.strip()][:5]
    basis = _NUMBERS.sub("#", message.split("\n")[0][:200]) + "|" + "|".join(_NUMBERS.sub("#", f) for f in frames)
    return hashlib.sha256(basis.encode("utf-8")).hexdigest()[:20]


def handle_report_error(store, uid, data, now) -> dict:
    """uid may be None: crashes before sign-in matter too."""
    if not isinstance(data, dict):
        raise MatchingError("invalid-argument", "Bad request")
    message = data.get("message")
    if not isinstance(message, str) or not message.strip():
        raise MatchingError("invalid-argument", "message is required")
    stack = data.get("stack") if isinstance(data.get("stack"), str) else ""
    build = _build(data)
    fp = fingerprint(message, stack)
    store.bump_client_error(fp, {
        "message": message[:MAX_MESSAGE], "stack": stack[:MAX_STACK], "fatal": data.get("fatal") is True,
        "platform": _platform(data), "appBuild": build, "uid": uid or "", "at": now,
    })
    return {"ok": True, "id": fp}
