"""Venue ranking for a pair, and bookable time slots.

Mirrored in Dart (lib/features/planner/domain/venue_scoring.dart) and checked
against shared fixtures (tools/planner/generate_fixtures.py).

Venue fields used here:
  cuisines [ids], dietOptions [veg|egg|vegan|jain|nonveg], allergyFriendly [ids],
  vibes [ids], priceBand (budget id), rating, lat, lon,
  opens "HH:MM", closes "HH:MM", closedOn [ISO weekday 1-7], tz
"""
from __future__ import annotations

import math
from datetime import date, datetime, timedelta, timezone
from typing import Optional
from zoneinfo import ZoneInfo

BUDGETS = ["lt1000", "1000_2500", "2500_5000", "gt5000"]

# A diet needs the venue to offer this; non-vegetarians can eat anywhere.
DIET_NEEDS = {"veg": "veg", "egg": "veg", "vegan": "vegan", "jain": "jain"}

WEIGHTS = {"cuisine": 0.35, "diet": 0.20, "vibe": 0.15, "budget": 0.15, "distance": 0.10, "rating": 0.05}
NEAR_KM = 15.0

SLOT_MINUTES = 30
LAST_SLOT_BEFORE_CLOSE = timedelta(minutes=60)
MIN_LEAD = timedelta(hours=2)
MAX_AHEAD_DAYS = 14


def _haversine_km(lat1, lon1, lat2, lon2) -> float:
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = math.radians(lat2 - lat1), math.radians(lon2 - lon1)
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 6371.0 * 2 * math.asin(math.sqrt(h))


def _round_half_up(x: float) -> int:
    return int(math.floor(x + 0.5))


def passes_hard_filters(venue: dict, people: list[dict]) -> bool:
    options = set(venue.get("dietOptions") or [])
    for p in people:
        need = DIET_NEEDS.get(p.get("diet") or "")
        if need and need not in options:
            return False
    allergies = {a for p in people for a in (p.get("allergies") or [])}
    return allergies <= set(venue.get("allergyFriendly") or [])


def _overlap_score(venue_items: list, a: list, b: list, both: float, either: float) -> float:
    shared = [x for x in a if x in b and x != "none"]
    union = set(a) | set(b)
    if any(x in venue_items for x in shared):
        return both
    if any(x in venue_items for x in union):
        return either
    return 0.0


def score_venue(venue: dict, a: dict, b: dict) -> Optional[dict]:
    """a, b: {"diet", "cuisines", "allergies", "budget", "vibes", "lat", "lon"}.
    Returns None if the venue can't work for both, else {"fit": 0-100, "distanceKm", parts...}."""
    if not passes_hard_filters(venue, [a, b]):
        return None

    cuisine = _overlap_score(venue.get("cuisines") or [], a.get("cuisines") or [], b.get("cuisines") or [], 1.0, 0.5)
    vibe = _overlap_score(venue.get("vibes") or [], a.get("vibes") or [], b.get("vibes") or [], 1.0, 0.6)

    vi = BUDGETS.index(venue["priceBand"])
    fits = [max(0.0, 1.0 - 0.5 * abs(BUDGETS.index(p["budget"]) - vi)) for p in (a, b) if p.get("budget") in BUDGETS]
    budget = sum(fits) / len(fits) if fits else 0.5

    pts = [(p["lat"], p["lon"]) for p in (a, b) if p.get("lat") is not None and p.get("lon") is not None]
    if pts:
        mid_lat = sum(x for x, _ in pts) / len(pts)
        mid_lon = sum(y for _, y in pts) / len(pts)
        km = _haversine_km(mid_lat, mid_lon, venue["lat"], venue["lon"])
    else:
        km = NEAR_KM
    distance = max(0.0, 1.0 - km / NEAR_KM)

    rating = min(1.0, max(0.0, (float(venue.get("rating", 3.0)) - 3.0) / 2.0))

    total = (WEIGHTS["cuisine"] * cuisine + WEIGHTS["diet"] + WEIGHTS["vibe"] * vibe
             + WEIGHTS["budget"] * budget + WEIGHTS["distance"] * distance + WEIGHTS["rating"] * rating)
    return {
        "fit": _round_half_up(total * 100),
        "distanceKm": round(km, 1),
        "cuisine": cuisine, "vibe": vibe, "budget": budget, "distance": distance, "rating": rating,
    }


def rank_venues(venues: list[dict], a: dict, b: dict) -> list[tuple[dict, dict]]:
    scored = [(v, s) for v in venues if (s := score_venue(v, a, b)) is not None]
    scored.sort(key=lambda vs: (-vs[1]["fit"], vs[1]["distanceKm"], vs[0]["name"]))
    return scored


# ------------------------------------------------------------------- slots
def _hm(s: str) -> tuple[int, int]:
    h, m = s.split(":")
    return int(h), int(m)


def slots_for_day(venue: dict, day: date, now: datetime) -> list[datetime]:
    """Bookable start times (UTC) on `day` (venue-local date): every 30 min from
    opening until an hour before closing, at least 2 hours from now."""
    if day.isoweekday() in (venue.get("closedOn") or []):
        return []
    tz = ZoneInfo(venue.get("tz", "Asia/Kolkata"))
    oh, om = _hm(venue["opens"])
    ch, cm = _hm(venue["closes"])
    t = datetime(day.year, day.month, day.day, oh, om, tzinfo=tz)
    last = datetime(day.year, day.month, day.day, ch, cm, tzinfo=tz) - LAST_SLOT_BEFORE_CLOSE
    out = []
    while t <= last:
        if t - now >= MIN_LEAD:
            out.append(t.astimezone(timezone.utc))
        t += timedelta(minutes=SLOT_MINUTES)
    return out


def bookable_days(venue: dict, now: datetime) -> list[date]:
    tz = ZoneInfo(venue.get("tz", "Asia/Kolkata"))
    today = now.astimezone(tz).date()
    return [d for d in (today + timedelta(days=i) for i in range(MAX_AHEAD_DAYS)) if slots_for_day(venue, d, now)]


def is_valid_slot(venue: dict, slot: datetime, now: datetime) -> bool:
    tz = ZoneInfo(venue.get("tz", "Asia/Kolkata"))
    local_day = slot.astimezone(tz).date()
    if (local_day - now.astimezone(tz).date()).days >= MAX_AHEAD_DAYS:
        return False
    return slot.astimezone(timezone.utc) in slots_for_day(venue, local_day, now)


def format_slot(slot: datetime, tz_name: str = "Asia/Kolkata") -> str:
    """'Sat 6 Dec, 7:30 PM' (same format as the app)."""
    t = slot.astimezone(ZoneInfo(tz_name))
    h = t.hour % 12 or 12
    return f"{t.strftime('%a')} {t.day} {t.strftime('%b')}, {h}:{t.minute:02d} {'AM' if t.hour < 12 else 'PM'}"
