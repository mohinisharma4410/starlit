"""Date invites (Phase 4): propose, respond, cancel, and reminders.

  dates/{dateId}: {pairId, users, people, venueId, venue{...}, slot, proposedBy,
                   status: proposed | accepted | declined | cancelled,
                   history[], reminders{"24h": bool, "2h": bool}}

Every change also drops a message into the pair's chat (type date_invite or
date_update, with dateId), so the chat shows a live invite card and the
other person gets a push through on_message_created.
"""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional

from matching.feed import MatchingError
from partners_link import notify_date_cancelled
from safety.first_dates import first_date_problem
from shop.gifts import on_date_cancelled, on_date_moved

from .met import CONFIRM_WINDOW, needs_check_in

from .venues import format_slot, is_valid_slot

ACTIVE = ("proposed", "accepted")
REMINDERS = (("2h", timedelta(hours=2)), ("24h", timedelta(hours=24)))


def _member(pair_or_date: Optional[dict], uid: str) -> bool:
    return bool(pair_or_date) and uid in (pair_or_date.get("users") or [])


def _name(doc: dict, uid: str) -> str:
    return ((doc.get("people") or {}).get(uid) or {}).get("name") or "Your match"


def _slot_from_ms(slot_ms) -> datetime:
    if not isinstance(slot_ms, (int, float)) or isinstance(slot_ms, bool):
        raise MatchingError("invalid-argument", "Pick a time.")
    return datetime.fromtimestamp(slot_ms / 1000, tz=timezone.utc)


def _venue_snapshot(venue_id: str, v: dict) -> dict:
    keys = ("name", "area", "priceBand", "costForTwo", "lat", "lon", "tz", "address")
    return {"id": venue_id, **{k: v.get(k) for k in keys}}


def handle_propose(store, uid: str, pair_id: str, venue_id: str, slot_ms, now: datetime) -> dict:
    pair = store.get_pair(pair_id) if isinstance(pair_id, str) and pair_id else None
    if not _member(pair, uid):
        raise MatchingError("permission-denied", "You can only plan dates with your matches.")
    if pair.get("closed"):
        raise MatchingError("failed-precondition", "This chat has ended.")
    venue = store.get_venue(venue_id) if isinstance(venue_id, str) and venue_id else None
    if not venue:
        raise MatchingError("not-found", "That place isn't available any more.")
    if not pair.get("dayOutUnlocked"):  # still the first date
        problem = first_date_problem(venue, store.get_safety_config())
        if problem:
            raise MatchingError("failed-precondition", problem)
    slot = _slot_from_ms(slot_ms)
    if not is_valid_slot(venue, slot, now):
        raise MatchingError("invalid-argument", "That time isn't available. Please pick another.")
    if store.active_dates(pair_id, now):
        raise MatchingError("failed-precondition",
                            "You already have a date in the works. Reply to it or cancel it first.")

    tz = venue.get("tz", "Asia/Kolkata")
    date = {
        "pairId": pair_id,
        "users": sorted(pair["users"]),
        "people": pair.get("people") or {},
        "venueId": venue_id,
        "venue": _venue_snapshot(venue_id, venue),
        "slot": slot,
        "proposedBy": uid,
        "status": "proposed",
        "history": [{"by": uid, "action": "proposed", "slot": slot}],
        "reminders": {},
    }
    # Phrased neutrally: the push shows it under the sender's name, the chat list as "You: ...".
    text = f"Date invite: {venue['name']}, {format_slot(slot, tz)} ✨"
    date_id = store.create_date(date, {"senderId": uid, "type": "date_invite", "text": text})
    return {"dateId": date_id}


def handle_respond(store, uid: str, date_id: str, action: str, slot_ms, now: datetime) -> dict:
    d = store.get_date(date_id) if isinstance(date_id, str) and date_id else None
    if not _member(d, uid):
        raise MatchingError("not-found", "That date isn't available.")
    if action not in ("accept", "decline", "counter", "cancel"):
        raise MatchingError("invalid-argument", "Unknown action.")

    status, slot = d["status"], d["slot"]
    venue = d.get("venue") or {}
    tz = venue.get("tz") or "Asia/Kolkata"
    when = format_slot(slot, tz)

    if action == "cancel":
        if status not in ACTIVE or slot <= now:
            raise MatchingError("failed-precondition", "This date can't be cancelled.")
        updates = {"status": "cancelled"}
        text = f"Cancelled the date at {venue.get('name')} ({when})"
    else:
        if status != "proposed":
            raise MatchingError("failed-precondition", "This invite has already been answered.")
        if uid == d["proposedBy"]:
            raise MatchingError("failed-precondition", "Waiting for your match to reply.")
        if slot <= now:
            raise MatchingError("failed-precondition", "This invite has expired. Suggest a new time.")
        if action == "accept":
            updates = {"status": "accepted"}
            text = f"Said yes! See you at {venue.get('name')}, {when} 🎉"
        elif action == "decline":
            updates = {"status": "declined"}
            text = f"Can't make it to {venue.get('name')} this time"
        else:  # counter: suggest another time at the same place
            new_slot = _slot_from_ms(slot_ms)
            full_venue = store.get_venue(d["venueId"]) or venue
            if not is_valid_slot(full_venue, new_slot, now):
                raise MatchingError("invalid-argument", "That time isn't available. Please pick another.")
            if new_slot == slot:
                raise MatchingError("invalid-argument", "Pick a different time.")
            updates = {"slot": new_slot, "proposedBy": uid, "reminders": {}}
            text = f"Suggested another time: {format_slot(new_slot, tz)}"
            slot = new_slot

    history = list(d.get("history") or []) + [{"by": uid, "action": action, "slot": slot}]
    store.update_date(date_id, {**updates, "history": history},
                      {"senderId": uid, "type": "date_update", "text": text})
    # Surprises (flowers / chocolates) follow the date.
    if updates.get("status") in ("cancelled", "declined"):
        on_date_cancelled(store, d, date_id)
        notify_date_cancelled(date_id)  # partner backend: release the table, refund what was paid
    elif action == "counter":
        on_date_moved(store, d, date_id, slot)
    return {"status": updates.get("status", "proposed")}


# --------------------------------------------------------------- reminders
def due_reminders(dates: list[tuple[str, dict]], now: datetime) -> list[tuple[str, str]]:
    """(dateId, "24h" | "2h" | "after") for accepted dates whose reminder is due and unsent.
    Before the date only the most urgent one is sent (no "tomorrow" after "in 2 hours").
    "after" is the "How did it go?" check-in, 3 hours after the start (Phase 6)."""
    out = []
    for date_id, d in dates:
        if d.get("status") != "accepted":
            continue
        left = d["slot"] - now
        if left <= timedelta(0):
            if needs_check_in(d, now) and not (d.get("reminders") or {}).get("after"):
                out.append((date_id, "after"))
            continue
        sent = d.get("reminders") or {}
        for kind, window in REMINDERS:
            if left <= window:
                if not sent.get(kind):
                    out.append((date_id, kind))
                break
    return out


def handle_reminders(store, notifier, now: datetime) -> int:
    dates = store.accepted_dates_between(now - CONFIRM_WINDOW, now + timedelta(hours=25))
    sent = 0
    for date_id, kind in due_reminders(dates, now):
        d = dict(dates)[date_id]
        venue = d.get("venue") or {}
        when = format_slot(d["slot"], venue.get("tz") or "Asia/Kolkata")
        answered = d.get("metConfirmations") or {}
        for uid in d["users"]:
            other = next((u for u in d["users"] if u != uid), uid)
            if kind == "after":
                if uid in answered:
                    continue  # they already told us
                title = "How did it go? 💕"
                body = f"Did you and {_name(d, other)} meet at {venue.get('name')}? Tap to tell us. It unlocks Day Out."
            else:
                title = "Your date is in 2 hours ✨" if kind == "2h" else "Date tomorrow ✨"
                body = f"{venue.get('name')} with {_name(d, other)} · {when}"
            notifier.send(uid, title, body, {"type": "date", "pairId": d["pairId"], "dateId": date_id})
        store.mark_reminded(date_id, kind)
        sent += 1
    return sent
