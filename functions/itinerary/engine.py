"""Day Out itinerary engine (Phase 7): pure functions, no Firestore.

Mirrored in Dart (lib/features/itinerary/domain/itinerary_engine.dart) and
checked against shared fixtures (tools/itinerary/generate_fixtures.py).

Times are whole minutes from local midnight (Asia/Kolkata for the launch city).

A plan is an ordered list of stops. Times are never stored: they are derived by
`schedule()` from the day's start, each stop's length, travel between stops and
an optional `notBefore` (a meal window, an opening time or a booked table).
So reordering, adding or removing a stop just re-flows the day.

Stop: {id, kind: food|activity|custom, refId, name, area, emoji, lat, lon,
       minutes, notBefore, costForTwo, meal, note, addedBy}
"""
from __future__ import annotations

from datetime import date, datetime, timedelta
from typing import Optional
from zoneinfo import ZoneInfo

from planner.venues import _haversine_km, _overlap_score, _round_half_up, score_venue

MOODS = ("chill", "adventurous", "foodie", "artsy")
BUDGETS = {"easy": 3000, "comfy": 6000, "splurge": None}   # most the day should cost, for two (₹)
CITY_CENTRE = (12.9716, 77.5946)

MAX_STOPS = 6
MAX_EDIT_STOPS = 10
MIN_STOP_MINUTES = 30
EARLIEST, LATEST = 7 * 60, 23 * 60 + 30
MIN_DAY, MAX_DAY = 3 * 60, 14 * 60
MAX_AHEAD_DAYS = 14
MAX_WAIT = 30            # the generator will wait this long for a place to open
MAX_HOP = 60             # ...and won't send you more than an hour across town

# Most of the day's budget one meal may use (percent), so lunch doesn't eat dinner's money.
MEAL_SHARE = {"brunch": 25, "lunch": 30, "coffee": 15, "dinner": 45}

# meal, arrive from, arrive by, minutes, venue categories that suit it, emoji
MEALS = (
    ("brunch", 9 * 60, 11 * 60 + 30, 75, ("cafe", "healthy", "south_indian", "garden"), "🥞"),
    ("lunch", 12 * 60 + 30, 14 * 60 + 30, 75,
     ("south_indian", "north_indian", "asian", "italian", "healthy", "mexican", "street_food", "garden"), "🍛"),
    ("coffee", 16 * 60, 17 * 60 + 30, 45, ("cafe", "garden", "healthy"), "☕"),
    ("dinner", 19 * 60, 21 * 60 + 30, 90,
     ("rooftop", "fine_dining", "italian", "asian", "north_indian", "mexican", "garden"), "🍽️"),
)


# ------------------------------------------------------------------ basics
def hm(s: str) -> int:
    h, m = s.split(":")
    return int(h) * 60 + int(m)


def fmt(minutes: int) -> str:
    return f"{minutes // 60:02d}:{minutes % 60:02d}"


def time_of_day(minute: int) -> str:
    if minute < 12 * 60:
        return "morning"
    if minute < 16 * 60 + 30:
        return "afternoon"
    if minute < 19 * 60:
        return "sunset"
    return "evening"


def _has_point(x: Optional[dict]) -> bool:
    return bool(x) and x.get("lat") is not None and x.get("lon") is not None


def travel_minutes(a: Optional[dict], b: Optional[dict]) -> int:
    """By cab/auto: 10 min to get going + 1.4x the straight line at 22 km/h, up to the next 5 min.
    15 min when either end has no location (a stop you added yourself)."""
    if not (_has_point(a) and _has_point(b)):
        return 15
    km = _haversine_km(a["lat"], a["lon"], b["lat"], b["lon"])
    raw = _round_half_up(10 + km * 1.4 * 60 / 22)
    return -(-raw // 5) * 5


def schedule(stops: list[dict], start: int) -> list[dict]:
    """[{travel, arrive, start, end, wait}] for each stop. The first stop is where you meet (no travel)."""
    out, t, prev = [], start, None
    for i, s in enumerate(stops):
        travel = 0 if i == 0 else travel_minutes(prev, s)
        arrive = t + travel
        begin = max(arrive, s.get("notBefore") or 0)
        end = begin + int(s["minutes"])
        out.append({"travel": travel, "arrive": arrive, "start": begin, "end": end, "wait": begin - arrive})
        t, prev = end, s
    return out


def total_cost(stops: list[dict]) -> int:
    return sum(int(s.get("costForTwo") or 0) for s in stops)


# --------------------------------------------------------------- inputs
def validate_inputs(inputs: dict, now: datetime, tz_name: str = "Asia/Kolkata") -> Optional[str]:
    """None if fine, else a friendly message."""
    try:
        day = date.fromisoformat(inputs["date"])
        start, end = hm(inputs["start"]), hm(inputs["end"])
    except (KeyError, TypeError, ValueError):
        return "Pick a day and a start and end time."
    if inputs.get("mood") not in MOODS:
        return "Pick a mood for the day."
    if inputs.get("budget") not in BUDGETS:
        return "Pick a budget."
    local_now = now.astimezone(ZoneInfo(tz_name))
    ahead = (day - local_now.date()).days
    if ahead < 0 or ahead >= MAX_AHEAD_DAYS:
        return "Pick a day in the next two weeks."
    if start < EARLIEST or end > LATEST:
        return "Days can run from 7:00 AM to 11:30 PM."
    if not MIN_DAY <= end - start <= MAX_DAY:
        return "Make the day between 3 and 14 hours long."
    if ahead == 0 and start < local_now.hour * 60 + local_now.minute + 60:
        return "Start at least an hour from now."
    return None


# --------------------------------------------------------------- tastes
def taste_of(profile: Optional[dict]) -> dict:
    p = profile or {}
    food, prefs, little, city = (p.get("foodPrefs") or {}), (p.get("datePrefs") or {}), \
        (p.get("littleThings") or {}), (p.get("city") or {})
    return {
        "diet": food.get("diet"), "cuisines": food.get("cuisines") or [], "allergies": food.get("allergies") or [],
        "budget": prefs.get("budget"), "vibes": prefs.get("vibes") or [], "hobbies": little.get("hobbies") or [],
        "lat": city.get("lat"), "lon": city.get("lon"),
    }


def start_point(a: dict, b: dict) -> dict:
    pts = [(p["lat"], p["lon"]) for p in (a, b) if _has_point(p)]
    if not pts:
        return {"lat": CITY_CENTRE[0], "lon": CITY_CENTRE[1]}
    return {"lat": sum(x for x, _ in pts) / len(pts), "lon": sum(y for _, y in pts) / len(pts)}


def _closeness(here: dict, there: dict) -> float:
    km = _haversine_km(here["lat"], here["lon"], there["lat"], there["lon"])
    return max(0.0, 100 - km * 100 / 12)


def score_activity(act: dict, a: dict, b: dict, mood: str, arrive: int, here: dict, last_kind: Optional[str]) -> int:
    interest = _overlap_score(act.get("interests") or [], a.get("hobbies") or [], b.get("hobbies") or [], 100, 50)
    vibe = _overlap_score(act.get("vibes") or [], a.get("vibes") or [], b.get("vibes") or [], 100, 60)
    mood_fit = 100 if mood in (act.get("moods") or []) else 0
    time_fit = 100 if time_of_day(arrive) in (act.get("bestTimes") or []) else 30
    total = (25 * interest + 25 * mood_fit + 10 * vibe + 15 * time_fit + 25 * _closeness(here, act)) / 100
    return _round_half_up(total) - (30 if act.get("kind") == last_kind else 0)


def score_food(venue: dict, a: dict, b: dict, mood: str, here: dict) -> Optional[int]:
    fit = score_venue(venue, a, b)
    if fit is None:
        return None
    bonus = 10 if mood == "foodie" and float(venue.get("rating", 0)) >= 4.5 else 0
    return _round_half_up(0.6 * fit["fit"] + 0.4 * _closeness(here, venue)) + bonus


# -------------------------------------------------------------- generate
def _food_stop(n: int, venue: dict, meal) -> dict:
    meal_id, _, _, minutes, _, emoji = meal
    return {"id": f"s{n}", "kind": "food", "refId": venue["id"], "name": venue["name"], "area": venue.get("area"),
            "emoji": emoji, "lat": venue["lat"], "lon": venue["lon"], "minutes": minutes, "notBefore": None,
            "costForTwo": int(venue.get("costForTwo") or 0), "meal": meal_id, "note": "", "addedBy": "auto"}


def _activity_stop(n: int, act: dict) -> dict:
    return {"id": f"s{n}", "kind": "activity", "refId": act["id"], "name": act["name"], "area": act.get("area"),
            "emoji": act.get("emoji") or "📍", "lat": act["lat"], "lon": act["lon"], "minutes": int(act["minutes"]),
            "notBefore": None, "costForTwo": int(act.get("costForTwo") or 0), "meal": None, "note": "",
            "addedBy": "auto"}


def _open_on(place: dict, weekday: int) -> bool:
    return weekday not in (place.get("closedOn") or [])


def generate(inputs: dict, a: dict, b: dict, venues: list[dict], activities: list[dict]) -> list[dict]:
    """A day of stops for two, from `inputs` {date, start, end, mood, budget}.

    Walks through the day: when a meal window is open it picks a place to eat,
    otherwise something to do; if nothing fits right now it waits 15 minutes and
    looks again. Highest score wins, ties go to the alphabetically-first name.
    """
    weekday = date.fromisoformat(inputs["date"]).isoweekday()
    start, end, mood = hm(inputs["start"]), hm(inputs["end"]), inputs["mood"]
    cap = BUDGETS[inputs["budget"]]
    here = start_point(a, b)
    stops: list[dict] = []
    had: set[str] = set()
    used: set[str] = set()
    last_kind: Optional[str] = None
    cursor = start

    def fits_budget(cost: int) -> bool:
        return cap is None or total_cost(stops) + cost <= cap

    def travel_to(place: dict) -> int:
        return travel_minutes(stops[-1], place) if stops else 0

    def latest(m) -> int:
        """Latest time this meal can start and still finish by the end of the day."""
        return min(m[2], end - m[3])

    def meal_possible(m) -> bool:
        return m[0] not in had and m[1] <= latest(m)

    def meal_due(arrive: int):
        for m in MEALS:
            if meal_possible(m) and m[1] - MAX_WAIT <= arrive <= latest(m):
                return m
        return None

    def blocks_meal(begin: int, finish: int) -> bool:
        """True if doing this now would leave no time to get to a meal still to come."""
        return any(meal_possible(m) and begin <= latest(m) and finish + 15 > latest(m) for m in MEALS)

    def meals_left(at: int) -> int:
        return sum(1 for m in MEALS if meal_possible(m) and latest(m) >= at)

    for _ in range(80):
        if len(stops) >= MAX_STOPS or end - cursor < MIN_STOP_MINUTES:
            break
        best = None  # (score, name, stop, begin, kind)
        meal = meal_due(cursor)
        if meal:
            for v in venues:
                if v["id"] in used or v.get("category") not in meal[4] or not _open_on(v, weekday):
                    continue
                if travel_to(v) > MAX_HOP:
                    continue
                begin = max(cursor + travel_to(v), meal[1])
                if begin > latest(meal) or begin < hm(v["opens"]) or begin + meal[3] > min(hm(v["closes"]), end):
                    continue
                cost = int(v.get("costForTwo") or 0)
                if not fits_budget(cost) or (cap is not None and cost > cap * MEAL_SHARE[meal[0]] // 100):
                    continue
                score = score_food(v, a, b, mood, stops[-1] if stops else here)
                if score is None:
                    continue
                if best is None or score > best[0] or (score == best[0] and v["name"] < best[1]):
                    best = (score, v["name"], _food_stop(len(stops) + 1, v, meal), begin, None)
            if best is None:
                had.add(meal[0])  # nowhere suitable (or affordable) for this meal: skip it
                meal = None
        if meal is None and len(stops) + meals_left(cursor) < MAX_STOPS:
            for act in activities:
                if act["id"] in used or not _open_on(act, weekday):
                    continue
                if travel_to(act) > MAX_HOP:
                    continue
                arrive = cursor + travel_to(act)
                begin = max(arrive, hm(act["opens"]))
                finish = begin + int(act["minutes"])
                if begin - arrive > MAX_WAIT or finish > min(hm(act["closes"]), end) or blocks_meal(begin, finish):
                    continue
                if not fits_budget(int(act.get("costForTwo") or 0)):
                    continue
                score = score_activity(act, a, b, mood, begin, stops[-1] if stops else here, last_kind)
                if best is None or score > best[0] or (score == best[0] and act["name"] < best[1]):
                    best = (score, act["name"], _activity_stop(len(stops) + 1, act), begin, act["kind"])
        if best is None:
            cursor += 15
            continue
        _, _, stop, begin, kind = best
        natural = (schedule(stops, start)[-1]["end"] + travel_to(stop)) if stops else start
        if begin > natural:
            stop["notBefore"] = begin
        if meal:
            had.add(meal[0])
        if kind:
            last_kind = kind
        used.add(stop["refId"])
        stops.append(stop)
        cursor = schedule(stops, start)[-1]["end"]
    return stops


# --------------------------------------------------------------- checks
def warnings_for(stops: list[dict], start: int, end: int, weekday: int,
                 places: dict[str, dict], bookings: dict[str, dict]) -> dict[str, list[str]]:
    """stopId -> short warnings (closed that day, closes before you leave, runs past the end,
    table booked for another time). `places` maps refId -> venue/activity."""
    out: dict[str, list[str]] = {}
    for s, t in zip(stops, schedule(stops, start)):
        w = []
        p = places.get(s.get("refId") or "")
        if p:
            if not _open_on(p, weekday):
                w.append("closed")
            else:
                if t["start"] < hm(p["opens"]):
                    w.append("not_open_yet")
                if t["end"] > hm(p["closes"]):
                    w.append("closes_early")
        if t["end"] > end:
            w.append("past_end")
        bk = bookings.get(s["id"])
        if bk and bk.get("status") == "confirmed" and abs(t["start"] - int(bk["slotMinute"])) > 15:
            w.append("booking_time")
        if w:
            out[s["id"]] = w
    return out


def slot_for(start_minute: int) -> int:
    """The bookable table time for a stop starting at `start_minute`: the next half hour."""
    return -(-start_minute // 30) * 30


def local_datetime(day: str, minute: int, tz_name: str = "Asia/Kolkata") -> datetime:
    d = date.fromisoformat(day)
    return datetime(d.year, d.month, d.day, tzinfo=ZoneInfo(tz_name)) + timedelta(minutes=minute)


