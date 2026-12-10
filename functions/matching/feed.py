"""Matching: who can see whom, how they score, and what happens on a swipe.

Pure logic. All reads and writes go through a `Store` (see store.py), so
everything here is unit-tested without Firebase.
"""
from __future__ import annotations

import math
from datetime import date
from typing import Iterable, Optional

from kundli_engine import MoonProfile, match, to_vibe

from .store import Store

FEED_LIMIT = 50
PAGE_SIZE = 20  # cards per get_feed call (Phase 10 paging)
CANDIDATE_POOL = 300  # profiles fetched per feed request before filtering
ENGINE_VERSION = "ashtakoota-v1"

# interestedIn value -> genders it covers
_GENDERS_FOR = {
    "men": {"man"},
    "women": {"woman"},
    "everyone": {"man", "woman", "nonbinary"},
}


class MatchingError(Exception):
    """Raised for requests the caller must not make. `code` maps to an HTTPS error."""

    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code  # "failed-precondition" | "invalid-argument" | "permission-denied" | "not-found"
        self.message = message


# ------------------------------------------------------------------ eligibility
def wanted_genders(profile: dict) -> set[str]:
    out: set[str] = set()
    for i in profile.get("interestedIn") or []:
        out |= _GENDERS_FOR.get(i, set())
    return out


def wants(viewer: dict, other: dict) -> bool:
    return other.get("gender") in wanted_genders(viewer)


def age_ok(viewer: dict, other: dict) -> bool:
    age = other.get("age")
    return isinstance(age, int) and viewer.get("ageMin", 21) <= age <= viewer.get("ageMax", 35)


def haversine_km(a: Optional[dict], b: Optional[dict]) -> Optional[float]:
    if not a or not b or "lat" not in a or "lat" not in b:
        return None
    lat1, lon1, lat2, lon2 = map(math.radians, (a["lat"], a["lon"], b["lat"], b["lon"]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 6371.0 * 2 * math.asin(math.sqrt(h))


def is_ready(profile: Optional[dict]) -> bool:
    """Finished, has stars, and not paused by Trust & Safety (Phase 9)."""
    return bool(profile and profile.get("onboardingComplete") and profile.get("kundliReady")
                and not profile.get("suspended"))


def mutually_eligible(me: dict, other: dict) -> tuple[bool, Optional[float]]:
    """Both want each other's gender, both fit each other's age range, and each
    is inside the other's distance radius. Returns (ok, distance_km)."""
    if not (wants(me, other) and wants(other, me) and age_ok(me, other) and age_ok(other, me)):
        return False, None
    d = haversine_km(me.get("city"), other.get("city"))
    if d is None:
        return False, None
    if d > me.get("maxDistanceKm", 25) or d > other.get("maxDistanceKm", 25):
        return False, d
    return True, d


# ---------------------------------------------------------------------- scoring
def moon_of(kundli: dict) -> MoonProfile:
    return MoonProfile(
        rashi=int(kundli["rashi"]),
        nakshatra=int(kundli["nakshatra"]),
        pada=int(kundli["pada"]),
        degree_in_sign=float(kundli["moonDegreeInSign"]),
    )


def score(me: dict, me_kundli: dict, other: dict, other_kundli: dict) -> dict:
    result = match(moon_of(me_kundli), moon_of(other_kundli), me.get("gender"), other.get("gender"))
    vibe = to_vibe(result)
    vibe["total"] = result.total
    return vibe


def shared_interests(me: dict, other: dict) -> dict:
    def common(path: tuple[str, str]) -> list[str]:
        a = (me.get(path[0]) or {}).get(path[1]) or []
        b = set((other.get(path[0]) or {}).get(path[1]) or [])
        return [x for x in a if x in b and x != "none"]

    return {
        "cuisines": common(("foodPrefs", "cuisines")),
        "vibes": common(("datePrefs", "vibes")),
        "hobbies": common(("littleThings", "hobbies")),
    }


def pair_id(a: str, b: str) -> str:
    return "_".join(sorted((a, b)))


def _card(uid: str, other: dict, vibe: dict, distance_km: float, shared: dict) -> dict:
    """Only public profile fields. Never birth data or kundli internals."""
    city = other.get("city") or {}
    return {
        "uid": uid,
        "name": other.get("name", ""),
        "age": other.get("age"),
        "city": f"{city.get('name', '')}, {city.get('region', '')}".strip(", "),
        "distanceKm": max(1, round(distance_km)),
        "photos": list(other.get("photos") or [])[:6],
        "bio": other.get("bio", ""),
        "percent": vibe["percent"],
        "tag": vibe["tag"],
        "emoji": vibe["emoji"],
        "line": vibe["line"],
        "highlights": vibe["highlights"],
        "breakdown": vibe["breakdown"],
        "verified": bool(other.get("verified")),
        "shared": shared,
    }


def build_feed(
    me_uid: str,
    me: dict,
    me_kundli: dict,
    candidates: Iterable[tuple[str, dict, Optional[dict]]],
    exclude: set[str],
    limit: int = FEED_LIMIT,
) -> list[dict]:
    """Rank candidates by match %, then distance. Skips anyone not ready,
    already swiped, blocked, or not a mutual fit."""
    cards = []
    for uid, other, other_kundli in candidates:
        if uid == me_uid or uid in exclude or not other_kundli or not is_ready(other):
            continue
        ok, distance = mutually_eligible(me, other)
        if not ok:
            continue
        vibe = score(me, me_kundli, other, other_kundli)
        cards.append(_card(uid, other, vibe, distance, shared_interests(me, other)))
    cards.sort(key=_sort_key)
    return cards[:limit]


# --------------------------------------------------------------------- handlers
def _sort_key(card: dict) -> tuple:
    return (-card["percent"], card["distanceKm"], card["uid"])


def _clean_cursor(after) -> Optional[tuple]:
    """The last card the app has: {percent, distanceKm, uid}. Paging by the sort
    key (not an offset) stays right while people are swiped out of the ranking."""
    if after is None:
        return None
    if not isinstance(after, dict):
        raise MatchingError("invalid-argument", "Bad page cursor")
    try:
        return (-int(after["percent"]), int(after["distanceKm"]), str(after["uid"]))
    except (KeyError, TypeError, ValueError) as e:
        raise MatchingError("invalid-argument", "Bad page cursor") from e


def handle_get_feed(store: Store, uid: str, limit: int = FEED_LIMIT, page_size: Optional[int] = None,
                    after=None) -> dict:
    """With page_size: one page after the `after` cursor, plus `next` (null at the end)."""
    me = store.get_profile(uid)
    if not me or not me.get("onboardingComplete"):
        raise MatchingError("failed-precondition", "Finish your profile first.")
    if me.get("suspended"):
        return {"status": "paused", "candidates": []}
    me_kundli = store.get_kundli(uid)
    if not me.get("kundliReady") or not me_kundli:
        return {"status": "stars_pending", "candidates": []}
    genders = sorted(wanted_genders(me))
    if not genders:
        return {"status": "ok", "candidates": []}

    rows = store.query_candidates(genders, me.get("ageMin", 21), me.get("ageMax", 35), CANDIDATE_POOL)
    kundlis = store.get_kundlis([u for u, _ in rows])
    exclude = store.swiped_ids(uid) | store.blocked_ids(uid) | {uid}
    if page_size is None:
        feed = build_feed(uid, me, me_kundli, ((u, p, kundlis.get(u)) for u, p in rows), exclude, limit)
        return {"status": "ok", "candidates": feed}
    if isinstance(page_size, bool) or not isinstance(page_size, int) or not 1 <= page_size <= FEED_LIMIT:
        raise MatchingError("invalid-argument", f"pageSize must be 1-{FEED_LIMIT}")
    cursor = _clean_cursor(after)
    ranked = build_feed(uid, me, me_kundli, ((u, p, kundlis.get(u)) for u, p in rows), exclude, CANDIDATE_POOL)
    if cursor is not None:
        ranked = [c for c in ranked if _sort_key(c) > cursor]
    page = ranked[:page_size]
    more = len(ranked) > page_size
    last = page[-1] if page else None
    nxt = {"percent": last["percent"], "distanceKm": last["distanceKm"], "uid": last["uid"]} if more and last else None
    return {"status": "ok", "candidates": page, "next": nxt}


def handle_swipe(store: Store, uid: str, target: str, action: str) -> dict:
    if action not in ("like", "pass"):
        raise MatchingError("invalid-argument", "action must be 'like' or 'pass'")
    if not isinstance(target, str) or not target or target == uid:
        raise MatchingError("invalid-argument", "Invalid target")

    me, other = store.get_profile(uid), store.get_profile(target)
    if not is_ready(me):
        raise MatchingError("failed-precondition", "Finish your profile first.")
    if not is_ready(other):
        raise MatchingError("not-found", "This profile is no longer available.")
    if target in store.blocked_ids(uid):
        raise MatchingError("not-found", "This profile is no longer available.")
    ok, _ = mutually_eligible(me, other)
    if not ok:
        # Stops anyone liking arbitrary users by calling the API directly.
        raise MatchingError("permission-denied", "You can only respond to people in your feed.")

    me_k, other_k = store.get_kundli(uid), store.get_kundli(target)
    vibe = score(me, me_k, other, other_k) if me_k and other_k else {"percent": None, "tag": None}

    def person(p: dict) -> dict:
        photos = p.get("photos") or []
        return {"name": p.get("name", ""), "photo": photos[0] if photos else None, "verified": bool(p.get("verified"))}

    pair = {
        "users": sorted((uid, target)),
        "people": {uid: person(me), target: person(other)},
        "matchPercent": vibe["percent"],
        "tag": vibe["tag"],
        "dayOutUnlocked": False,
        "engine": ENGINE_VERSION,
        "completedBy": uid,  # whose like made the match (they see it in-app; the other gets a push)
        "lastMessage": None,
        "lastSenderId": None,
        "unread": {uid: 0, target: 0},
        "readAt": {},
    }
    matched_pair = store.record_swipe(uid, target, action, vibe["percent"], pair_id(uid, target), pair)
    return {"matched": matched_pair is not None, "pairId": matched_pair}


def birthdays_to_refresh(today: date) -> list[tuple[int, int]]:
    """(month, day) birthdays whose age ticks over today. People born on
    29 Feb get theirs on 1 Mar in non-leap years."""
    days = [(today.month, today.day)]
    leap = today.year % 4 == 0 and (today.year % 100 != 0 or today.year % 400 == 0)
    if today.month == 3 and today.day == 1 and not leap:
        days.append((2, 29))
    return days


def handle_refresh_ages(store: Store, today: date, key: bytes | None = None) -> int:
    """Birthdays today: plain-text birth docs (before Phase 9) by month/day, and
    encrypted ones by their keyed birthday tag (decrypted here for the year)."""
    from safety.crypto import birthday_tag, unseal

    updated = 0
    for month, day in birthdays_to_refresh(today):
        for uid, year in store.births_on(month, day):
            store.set_age(uid, today.year - year)
            updated += 1
        if key is not None:
            for uid, doc in store.births_tagged(birthday_tag(month, day, key)):
                store.set_age(uid, today.year - int(unseal(doc, key, uid)["year"]))
                updated += 1
    return updated
