"""Your rights under India's DPDP Act: see your data, and erase it.

export_my_data      everything Starlit holds about you, as JSON (your profile,
                    birth details, matches, messages you sent, dates, orders,
                    reports you made, consents)
delete_my_account   erases it: profile, photos, birth details, likes, blocks,
                    plans; your messages are blanked; matches are closed and show
                    "Deleted user"; upcoming dates are cancelled (tables released,
                    surprises refunded). Kept, as the privacy policy says: reports
                    about you (for safety, 180 days) and payment records (for tax
                    law, in the partner backend). Then your sign-in is removed.
"""
from __future__ import annotations

from datetime import datetime

from matching.feed import MatchingError

from .crypto import unseal
from .reports import close_pair

CONFIRM_WORD = "DELETE"


def _plain(v):
    if isinstance(v, datetime):
        return v.isoformat()
    if isinstance(v, dict):
        return {k: _plain(x) for k, x in v.items()}
    if isinstance(v, (list, tuple)):
        return [_plain(x) for x in v]
    return v


def handle_export(store, uid: str, key: bytes | None) -> dict:
    birth_doc = store.get_birth_doc(uid)
    birth = None
    if birth_doc:
        try:
            birth = unseal(birth_doc, key, uid) if key else (None if birth_doc.get("ct") else birth_doc)
        except Exception:
            birth = None
    pairs = store.pairs_of(uid)
    data = {
        "exportedFor": uid,
        "profile": store.get_profile(uid),
        "birthDetails": birth,
        "starsSummary": store.get_stars(uid),
        "consents": store.get_consents(uid),
        "matches": [{"pairId": pid, "with": next((v.get("name") for k, v in (p.get("people") or {}).items() if k != uid), None),
                     "matchedAt": p.get("createdAt"), "closed": bool(p.get("closed"))} for pid, p in pairs],
        "messagesYouSent": store.messages_by(uid),
        "dates": [{"dateId": i, "venue": (d.get("venue") or {}).get("name"), "slot": d.get("slot"),
                   "status": d.get("status")} for i, d in store.dates_of(uid)],
        "surpriseOrders": store.orders_of(uid),
        "reportsYouMade": [{"reason": r.get("reason"), "createdAt": r.get("createdAt"), "status": r.get("status")}
                           for r in store.reports_made(uid)],
        "verification": {k: v for k, v in (store.get_verification(uid) or {}).items() if k in ("status", "submittedAt")},
    }
    return _plain(data)


def handle_delete_account(store, uid: str, confirm, now) -> dict:
    if confirm != CONFIRM_WORD:
        raise MatchingError("invalid-argument", f'Type {CONFIRM_WORD} to confirm.')
    for pid, p in store.pairs_of(uid):
        other = next((u for u in p.get("users") or [] if u != uid), None)
        if other:
            close_pair(store, uid, other, now)
        store.anonymise_in_pair(pid, uid)
    store.redact_messages_by(uid)
    store.delete_day_outs_of(uid)
    store.anonymise_reports_by(uid)
    store.delete_user_data(uid)          # users/{uid} (+ private, orders), swipes, blocks, verification
    store.delete_files(f"users/{uid}/")
    store.delete_files(f"verifications/{uid}/")
    store.delete_auth_user(uid)
    return {"ok": True}
