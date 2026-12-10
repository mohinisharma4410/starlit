"""First-date check-in (Phase 6): "Did you meet?" -> unlock Day Out.

  dates/{id}.metConfirmations{uid: bool}   each person's answer (written atomically)
  dates/{id}.status                         accepted -> completed (both met) | missed (someone said no)
  pairs/{pairId}.dayOutUnlocked = true      + firstDateId, unlockedAt  (server only)
  venueFeedback/{dateId}_{uid}              optional private feedback (server only, never shown to the match)
"""
from __future__ import annotations

from datetime import datetime, timedelta

from matching.feed import MatchingError

CONFIRM_WINDOW = timedelta(days=7)   # how long after the date people can check in
AFTER_DELAY = timedelta(hours=3)     # when the "How did it go?" push goes out
MAX_FEEDBACK_NOTE = 300


def _validate_feedback(fb) -> dict | None:
    if fb is None:
        return None
    if not isinstance(fb, dict) or not set(fb) <= {"venueRating", "wouldGoAgain", "note"}:
        raise MatchingError("invalid-argument", "Invalid feedback.")
    rating, again, note = fb.get("venueRating"), fb.get("wouldGoAgain"), fb.get("note")
    if rating is not None and (isinstance(rating, bool) or not isinstance(rating, int) or not 1 <= rating <= 5):
        raise MatchingError("invalid-argument", "Rating must be 1 to 5 stars.")
    if again is not None and not isinstance(again, bool):
        raise MatchingError("invalid-argument", "Invalid feedback.")
    if note is not None and (not isinstance(note, str) or len(note) > MAX_FEEDBACK_NOTE):
        raise MatchingError("invalid-argument", f"Notes can be up to {MAX_FEEDBACK_NOTE} characters.")
    out = {"venueRating": rating, "wouldGoAgain": again, "note": (note or "").strip()}
    return out if (rating is not None or again is not None or out["note"]) else None


def handle_confirm_met(store, uid: str, date_id: str, met, feedback, now: datetime) -> dict:
    d = store.get_date(date_id) if isinstance(date_id, str) and date_id else None
    if not d or uid not in (d.get("users") or []):
        raise MatchingError("not-found", "That date isn't available.")
    if not isinstance(met, bool):
        raise MatchingError("invalid-argument", "Tell us whether you met.")

    status = d.get("status")
    if status == "completed":
        return {"status": "completed", "dayOutUnlocked": True}  # already done; answering again is harmless
    if status != "accepted":
        raise MatchingError("failed-precondition", "Only confirmed dates can be checked in.")
    if now < d["slot"]:
        raise MatchingError("failed-precondition", "You can tell us once the date has started.")
    if now > d["slot"] + CONFIRM_WINDOW:
        raise MatchingError("failed-precondition", "This check-in has closed.")
    fb = _validate_feedback(feedback)

    confirmations = store.record_met(date_id, uid, met)  # atomic; returns everyone's answers so far
    if fb:
        store.save_feedback(date_id, uid, {**fb, "venueId": d.get("venueId"), "pairId": d.get("pairId"), "at": now})

    if not met:
        store.update_date(date_id, {"status": "missed"}, {
            "senderId": uid, "type": "date_update",
            "text": "Looks like the date didn't happen this time. Plan another? ☕",
        })
        return {"status": "missed", "dayOutUnlocked": False}

    if all(confirmations.get(u) is True for u in d["users"]):
        store.update_date(date_id, {"status": "completed", "completedAt": now}, {
            "senderId": uid, "type": "date_update",
            "text": "You both said you met 💕 Day Out is unlocked 🗺️",
        })
        store.unlock_day_out(d["pairId"], date_id, now)
        return {"status": "completed", "dayOutUnlocked": True}
    return {"status": "waiting", "dayOutUnlocked": False}


def needs_check_in(d: dict, now: datetime) -> bool:
    """Accepted, started at least AFTER_DELAY ago, still within the window."""
    return (d.get("status") == "accepted"
            and d["slot"] + AFTER_DELAY <= now <= d["slot"] + CONFIRM_WINDOW)
