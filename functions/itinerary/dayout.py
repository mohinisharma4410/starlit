"""Day Out plans (Phase 7): generate, book a table, and tell the other person about changes.

  dayOuts/{pairId}   one shared plan per pair (members read; members edit `stops` directly
                     through a transaction, see firestore.rules; everything else is server-written)
    pairId, users, people, inputs{date,start,end,mood,budget}, stops[], bookings{stopId: {...}},
    version, lastChange{by, kind: generate|edit|book, summary, at}, updatedBy, updatedAt,
    createdAt, lastNotifiedAt
"""
from __future__ import annotations

from datetime import datetime, timedelta

from matching.feed import MatchingError
from planner.venues import format_slot, is_valid_slot

from .engine import MAX_EDIT_STOPS, generate, local_datetime, schedule, slot_for, taste_of, validate_inputs

NOTIFY_EVERY = timedelta(minutes=10)   # at most one "suggested a change" push per 10 minutes
DEFAULT_CITY = "bengaluru"


def _member(doc, uid) -> bool:
    return bool(doc) and uid in (doc.get("users") or [])


def _name(doc: dict, uid: str) -> str:
    return ((doc.get("people") or {}).get(uid) or {}).get("name") or "Your match"


def _city_key(profile: dict | None) -> str:
    name = ((profile or {}).get("city") or {}).get("name") or ""
    return {"bangalore": "bengaluru", "bengaluru": "bengaluru"}.get(name.strip().lower(), DEFAULT_CITY)


def handle_generate(store, uid: str, pair_id: str, inputs, now: datetime) -> dict:
    pair = store.get_pair(pair_id) if isinstance(pair_id, str) and pair_id else None
    if not _member(pair, uid):
        raise MatchingError("permission-denied", "You can only plan a Day Out with your matches.")
    if not pair.get("dayOutUnlocked"):
        raise MatchingError("failed-precondition", "Day Out unlocks after your first date.")
    if not isinstance(inputs, dict):
        raise MatchingError("invalid-argument", "Pick a day and a start and end time.")
    inputs = {k: inputs.get(k) for k in ("date", "start", "end", "mood", "budget")}
    problem = validate_inputs(inputs, now)
    if problem:
        raise MatchingError("invalid-argument", problem)

    users = sorted(pair["users"])
    profiles = [store.get_profile(u) for u in users]
    a, b = (taste_of(p) for p in profiles)
    city = _city_key(store.get_profile(uid))
    venues, activities = store.venues_in(city), store.activities_in(city)
    if not venues or not activities:
        raise MatchingError("failed-precondition", "Day Out isn't available in your city yet.")
    stops = generate(inputs, a, b, venues, activities)
    if not stops:
        raise MatchingError("failed-precondition",
                            "We couldn't fit anything into that day. Try a longer day or a bigger budget.")

    existing = store.get_day_out(pair_id) or {}
    version = int(existing.get("version") or 0) + 1
    summary = "made a new plan" if existing else "planned your Day Out"
    store.put_day_out(pair_id, {
        "pairId": pair_id, "users": users, "people": pair.get("people") or {}, "inputs": inputs,
        "stops": stops, "bookings": {}, "version": version,
        "lastChange": {"by": uid, "kind": "generate", "summary": summary, "at": now},
        "updatedBy": uid, "updatedAt": now, "createdAt": existing.get("createdAt") or now,
        "lastNotifiedAt": existing.get("lastNotifiedAt"),
    })
    released = [bk for bk in (existing.get("bookings") or {}).values() if bk.get("status") == "confirmed"]
    if released:
        store.post_message(pair_id, {
            "senderId": uid, "type": "date_update",
            "text": "New Day Out plan. The earlier table booking was released.",
        })
    return {"version": version, "stops": len(stops)}


def handle_book_stop(store, uid: str, pair_id: str, stop_id: str, now: datetime) -> dict:
    """Book the table for a meal stop at the time the plan reaches it (rounded up to the half hour)."""
    plan = store.get_day_out(pair_id) if isinstance(pair_id, str) and pair_id else None
    if not _member(plan, uid):
        raise MatchingError("not-found", "That plan isn't available.")
    result: dict = {}

    def apply(doc: dict) -> dict:
        stops = list(doc.get("stops") or [])
        index = next((i for i, s in enumerate(stops) if s.get("id") == stop_id), None)
        if index is None:
            raise MatchingError("not-found", "That stop isn't in the plan any more.")
        stop = dict(stops[index])
        if stop.get("kind") != "food" or not stop.get("refId"):
            raise MatchingError("invalid-argument", "Only places to eat can be booked.")
        venue = store.get_venue(stop["refId"])
        if not venue:
            raise MatchingError("not-found", "That place isn't available any more.")
        inputs = doc["inputs"]
        begin = schedule(stops, _hm(inputs["start"]))[index]["start"]
        slot_minute = slot_for(begin)
        current = (doc.get("bookings") or {}).get(stop_id) or {}
        if current.get("status") == "confirmed" and current.get("slotMinute") == slot_minute:
            result.update(slotMinute=slot_minute, already=True)
            return {}
        when = local_datetime(inputs["date"], slot_minute, venue.get("tz", "Asia/Kolkata"))
        if not is_valid_slot(venue, when, now):
            raise MatchingError("failed-precondition",
                                f"{venue['name']} can't take a booking then. Try moving it to another time.")
        stop["notBefore"] = slot_minute
        stops[index] = stop
        result.update(slotMinute=slot_minute, venueName=venue["name"],
                      label=format_slot(when, venue.get("tz", "Asia/Kolkata")))
        return {
            "stops": stops,
            f"bookings.{stop_id}": {"status": "confirmed", "venueId": stop["refId"], "venueName": venue["name"],
                                    "slotMinute": slot_minute, "by": uid, "at": now},
            "version": int(doc.get("version") or 0) + 1,
            "lastChange": {"by": uid, "kind": "book", "summary": f"booked a table at {venue['name']}", "at": now},
            "updatedBy": uid, "updatedAt": now,
        }

    store.update_day_out(pair_id, apply)
    if not result.get("already"):
        store.post_message(pair_id, {
            "senderId": uid, "type": "date_update",
            "text": f"Table booked at {result['venueName']} for our Day Out: {result['label']} 🍽️",
        })
    return {"slotMinute": result["slotMinute"]}


def handle_day_out_written(store, notifier, pair_id: str, before: dict | None, after: dict | None,
                           now: datetime) -> None:
    """Firestore trigger: release bookings for removed stops, and tell the other person."""
    if not after:
        return
    change = after.get("lastChange") or {}
    if before and (before.get("lastChange") or {}) == change:
        return  # our own housekeeping write
    updates: dict = {}

    stop_ids = {s.get("id") for s in after.get("stops") or []}
    for sid, bk in (after.get("bookings") or {}).items():
        if bk.get("status") == "confirmed" and sid not in stop_ids:
            updates[f"bookings.{sid}.status"] = "released"
            store.post_message(pair_id, {
                "senderId": change.get("by") or "", "type": "date_update",
                "text": f"Released the table at {bk.get('venueName') or 'the restaurant'} (it's no longer in the plan).",
            })

    by = change.get("by")
    other = next((u for u in after.get("users") or [] if u != by), None)
    kind = change.get("kind")
    if other and by in (after.get("users") or []):
        data = {"type": "dayOut", "pairId": pair_id}
        name = _name(after, by)
        if kind == "generate":
            title = f"{name} made a new Day Out plan 🗺️" if before else f"{name} planned your Day Out 🗺️"
            notifier.send(other, title, f"{len(after.get('stops') or [])} stops. Tap to see the day.", data)
            updates["lastNotifiedAt"] = now
        elif kind == "edit":
            last = after.get("lastNotifiedAt")
            if not last or now - last >= NOTIFY_EVERY:
                summary = (change.get("summary") or "").strip()
                notifier.send(other, f"{name} suggested a change ✏️",
                              f"{name} {summary}." if summary else "Tap to see the new plan.", data)
                updates["lastNotifiedAt"] = now
    if updates:
        store.patch_day_out(pair_id, updates)


def _hm(s: str) -> int:
    h, m = s.split(":")
    return int(h) * 60 + int(m)


__all__ = ["handle_generate", "handle_book_stop", "handle_day_out_written", "NOTIFY_EVERY", "MAX_EDIT_STOPS"]
