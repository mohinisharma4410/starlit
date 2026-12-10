"""Phase 7: Day Out itinerary engine, plans, bookings and change notifications."""
import json
import sys
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from fakes import FakeNotifier, InMemoryStore  # noqa: E402
from itinerary import handle_book_stop, handle_day_out_written, handle_generate  # noqa: E402
from itinerary.engine import (  # noqa: E402
    BUDGETS, MAX_STOPS, MEALS, MOODS, generate, hm, schedule, taste_of, total_cost, travel_minutes,
    validate_inputs, warnings_for,
)
from matching import MatchingError, handle_swipe  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
VENUES = json.loads((ROOT / "assets/data/venues_bengaluru.json").read_text(encoding="utf-8"))["venues"]
ACTIVITIES = json.loads((ROOT / "assets/data/activities_bengaluru.json").read_text(encoding="utf-8"))["activities"]
PLACES = {p["id"]: p for p in VENUES + ACTIVITIES}

IST = ZoneInfo("Asia/Kolkata")
NOW = datetime(2026, 12, 7, 10, 0, tzinfo=IST)      # Monday
SATURDAY = "2026-12-12"

A = {"diet": "nonveg", "cuisines": ["italian", "cafe_bakery"], "allergies": [], "budget": "1000_2500",
     "vibes": ["outdoorsy", "cosy"], "hobbies": ["photography", "reading"], "lat": 12.97, "lon": 77.64}
B = {"diet": "veg", "cuisines": ["south_indian", "italian"], "allergies": [], "budget": "1000_2500",
     "vibes": ["live_music", "outdoorsy"], "hobbies": ["photography", "music"], "lat": 12.93, "lon": 77.58}


def day(start="11:00", end="21:00", mood="chill", budget="comfy", date=SATURDAY):
    return {"date": date, "start": start, "end": end, "mood": mood, "budget": budget}


# ------------------------------------------------------------------ engine
def test_travel_time():
    assert travel_minutes({"lat": 12.97, "lon": 77.6}, {"lat": 12.97, "lon": 77.6}) == 10, "just getting going"
    assert travel_minutes({"lat": 12.97, "lon": 77.6}, {"name": "Picnic", "lat": None, "lon": None}) == 15
    across = travel_minutes({"lat": 13.0353, "lon": 77.5939}, {"lat": 12.9102, "lon": 77.6455})  # Hebbal -> HSR
    assert across % 5 == 0 and 60 <= across <= 90


def test_schedule_waits_for_not_before_and_flows_on():
    stops = [{"id": "a", "minutes": 60, "lat": None, "lon": None},
             {"id": "b", "minutes": 30, "lat": None, "lon": None, "notBefore": 13 * 60},
             {"id": "c", "minutes": 45, "lat": None, "lon": None}]
    t = schedule(stops, 11 * 60)
    assert [(x["start"], x["end"]) for x in t] == [(660, 720), (780, 810), (825, 870)]
    assert t[1]["wait"] == 780 - 735 and t[0]["travel"] == 0 and t[2]["travel"] == 15


@pytest.mark.parametrize("mood", MOODS)
@pytest.mark.parametrize("budget", list(BUDGETS))
@pytest.mark.parametrize("hours", [("07:00", "11:00"), ("09:00", "14:00"), ("11:00", "21:00"),
                                   ("16:00", "23:00"), ("10:00", "23:30")])
def test_generated_days_are_always_doable(mood, budget, hours):
    inputs = day(hours[0], hours[1], mood, budget)
    stops = generate(inputs, A, B, VENUES, ACTIVITIES)
    start, end = hm(hours[0]), hm(hours[1])
    weekday = 6
    assert 0 < len(stops) <= MAX_STOPS
    assert len({s["refId"] for s in stops}) == len(stops), "no place twice"
    cap = BUDGETS[budget]
    assert cap is None or total_cost(stops) <= cap
    assert warnings_for(stops, start, end, weekday, PLACES, {}) == {}, "open, and done by the end of the day"
    meals = {m[0]: m for m in MEALS}
    for s, t in zip(stops, schedule(stops, start)):
        if s["kind"] == "food":
            m = meals[s["meal"]]
            assert m[1] <= t["start"] <= m[2], f"{s['meal']} at {t['start']}"
    assert len([s for s in stops if s["kind"] == "food"]) == len({s["meal"] for s in stops if s["kind"] == "food"})


def test_a_long_day_has_the_meals_and_suits_the_pair():
    stops = generate(day(), A, B, VENUES, ACTIVITIES)
    assert [s["meal"] for s in stops if s["kind"] == "food"] == ["brunch", "lunch", "dinner"]
    acts = [PLACES[s["refId"]] for s in stops if s["kind"] == "activity"]
    assert any(set(a["interests"]) & {"photography"} for a in acts), "they both like photography"
    assert all("chill" in a["moods"] for a in acts[:2])


def test_mood_changes_the_day():
    picks = {m: [s["refId"] for s in generate(day(mood=m), A, B, VENUES, ACTIVITIES) if s["kind"] == "activity"]
             for m in MOODS}
    assert len({tuple(v) for v in picks.values()}) >= 3


def test_diets_are_respected():
    vegan = {**B, "diet": "vegan"}
    for s in generate(day(mood="foodie"), A, vegan, VENUES, ACTIVITIES):
        if s["kind"] == "food":
            assert "vegan" in PLACES[s["refId"]]["dietOptions"]


def test_closed_days_are_skipped():
    monday = "2026-12-14"
    for s in generate(day("10:00", "18:00", "artsy", date=monday), A, B, VENUES, ACTIVITIES):
        assert 1 not in PLACES[s["refId"]].get("closedOn", [])


@pytest.mark.parametrize("inputs,message", [
    (day(date="2026-12-06"), "next two weeks"),
    (day(date="2026-12-21"), "next two weeks"),
    (day("06:00", "12:00"), "7:00 AM"),
    (day("11:00", "13:00"), "between 3 and 14 hours"),
    (day(mood="sleepy"), "mood"),
    (day(budget="free"), "budget"),
    (day("10:30", "18:00", date="2026-12-07"), "an hour from now"),
    ({"date": "soon"}, "Pick a day"),
])
def test_bad_inputs(inputs, message):
    assert message in validate_inputs(inputs, NOW)


def test_good_inputs():
    assert validate_inputs(day(), NOW) is None
    assert validate_inputs(day("11:30", "20:00", date="2026-12-07"), NOW) is None


def test_taste_from_profile():
    t = taste_of({"foodPrefs": {"diet": "veg", "cuisines": ["italian"]}, "datePrefs": {"vibes": ["cosy"]},
                  "littleThings": {"hobbies": ["art"]}, "city": {"lat": 1.0, "lon": 2.0}})
    assert t["hobbies"] == ["art"] and t["diet"] == "veg" and t["lat"] == 1.0
    assert taste_of(None)["cuisines"] == []


# ------------------------------------------------------------------ plans
@pytest.fixture
def world():
    s = InMemoryStore()
    s.add_user("arjun", gender="man", wants=["women"], age=27, moon_longitude=113.59)
    s.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46)
    s.add_user("kabir", gender="man", wants=["women"], age=28, moon_longitude=50.0)
    handle_swipe(s, "arjun", "meera", "like")
    handle_swipe(s, "meera", "arjun", "like")
    for v in VENUES:
        s.venues[v["id"]] = {k: x for k, x in v.items() if k != "id"}
    for a in ACTIVITIES:
        s.activities[a["id"]] = {k: x for k, x in a.items() if k != "id"}
    s.pairs["arjun_meera"]["dayOutUnlocked"] = True
    return s


def test_day_out_needs_the_first_date_first(world):
    world.pairs["arjun_meera"]["dayOutUnlocked"] = False
    with pytest.raises(MatchingError) as e:
        handle_generate(world, "arjun", "arjun_meera", day(), NOW)
    assert e.value.code == "failed-precondition"
    with pytest.raises(MatchingError) as e:
        handle_generate(world, "kabir", "arjun_meera", day(), NOW)
    assert e.value.code == "permission-denied"


def test_generate_saves_a_shared_plan(world):
    assert handle_generate(world, "arjun", "arjun_meera", day(), NOW)["version"] == 1
    plan = world.day_outs["arjun_meera"]
    assert plan["users"] == ["arjun", "meera"] and plan["inputs"]["mood"] == "chill"
    assert plan["lastChange"]["kind"] == "generate" and plan["lastChange"]["by"] == "arjun"
    assert plan["stops"] and plan["bookings"] == {}
    with pytest.raises(MatchingError) as e:
        handle_generate(world, "arjun", "arjun_meera", day(mood="moody"), NOW)
    assert e.value.code == "invalid-argument"


def _lunch(world):
    return next(s for s in world.day_outs["arjun_meera"]["stops"] if s.get("meal") == "lunch")


def test_book_a_meal_stop(world):
    handle_generate(world, "arjun", "arjun_meera", day(), NOW)
    lunch = _lunch(world)
    result = handle_book_stop(world, "meera", "arjun_meera", lunch["id"], NOW)
    assert result["slotMinute"] % 30 == 0
    plan = world.day_outs["arjun_meera"]
    bk = plan["bookings"][lunch["id"]]
    assert bk["status"] == "confirmed" and bk["by"] == "meera" and bk["venueId"] == lunch["refId"]
    booked_stop = next(s for s in plan["stops"] if s["id"] == lunch["id"])
    assert booked_stop["notBefore"] == result["slotMinute"], "the plan now waits for the table"
    assert plan["version"] == 2 and plan["lastChange"]["kind"] == "book"
    assert world.messages["arjun_meera"][-1]["text"].startswith(f"Table booked at {lunch['name']}")

    n = len(world.messages["arjun_meera"])
    handle_book_stop(world, "meera", "arjun_meera", lunch["id"], NOW)
    assert len(world.messages["arjun_meera"]) == n, "booking again changes nothing"


def test_only_meals_can_be_booked_and_only_when_bookable(world):
    handle_generate(world, "arjun", "arjun_meera", day(), NOW)
    activity = next(s for s in world.day_outs["arjun_meera"]["stops"] if s["kind"] == "activity")
    with pytest.raises(MatchingError) as e:
        handle_book_stop(world, "arjun", "arjun_meera", activity["id"], NOW)
    assert e.value.code == "invalid-argument"
    with pytest.raises(MatchingError) as e:
        handle_book_stop(world, "arjun", "arjun_meera", "nope", NOW)
    assert e.value.code == "not-found"
    with pytest.raises(MatchingError) as e:
        handle_book_stop(world, "kabir", "arjun_meera", "s1", NOW)
    assert e.value.code == "not-found"

    # Today's plan: brunch starting within 2 hours can't be booked any more.
    handle_generate(world, "arjun", "arjun_meera", day("11:00", "20:00", date="2026-12-07"), NOW)
    first = world.day_outs["arjun_meera"]["stops"][0]
    if first["kind"] == "food":
        with pytest.raises(MatchingError) as e:
            handle_book_stop(world, "arjun", "arjun_meera", first["id"], NOW)
        assert e.value.code == "failed-precondition"


def test_regenerating_releases_bookings(world):
    handle_generate(world, "arjun", "arjun_meera", day(), NOW)
    handle_book_stop(world, "meera", "arjun_meera", _lunch(world)["id"], NOW)
    assert handle_generate(world, "meera", "arjun_meera", day(mood="artsy"), NOW)["version"] == 3
    assert world.day_outs["arjun_meera"]["bookings"] == {}
    assert "booking was released" in world.messages["arjun_meera"][-1]["text"]


# ------------------------------------------------------------- the trigger
def _written(world, notifier, before, now=NOW):
    handle_day_out_written(world, notifier, "arjun_meera", before, world.get_day_out("arjun_meera"), now)


def test_new_plan_tells_the_other_person(world):
    handle_generate(world, "arjun", "arjun_meera", day(), NOW)
    notifier = FakeNotifier()
    _written(world, notifier, None)
    assert [(n["uid"], n["title"]) for n in notifier.sent] == [("meera", "Arjun planned your Day Out 🗺️")]
    assert notifier.sent[0]["data"] == {"type": "dayOut", "pairId": "arjun_meera"}
    assert world.day_outs["arjun_meera"]["lastNotifiedAt"] == NOW

    before = world.get_day_out("arjun_meera")
    _written(world, notifier, before)  # our own housekeeping write: nothing more
    assert len(notifier.sent) == 1


def _edit(world, uid, summary, at, mutate=None):
    before = world.get_day_out("arjun_meera")
    doc = world.day_outs["arjun_meera"]
    if mutate:
        mutate(doc)
    doc["version"] += 1
    doc["lastChange"] = {"by": uid, "kind": "edit", "summary": summary, "at": at}
    return before


def test_edits_notify_at_most_every_ten_minutes(world):
    handle_generate(world, "arjun", "arjun_meera", day(), NOW)
    notifier = FakeNotifier()
    _written(world, notifier, None)

    t = NOW + timedelta(minutes=5)
    before = _edit(world, "meera", "moved Silver Oak Park earlier", t)
    _written(world, notifier, before, t)
    assert len(notifier.sent) == 1, "Arjun was told about the plan 5 minutes ago"

    t = NOW + timedelta(minutes=12)
    before = _edit(world, "meera", "added a note", t)
    _written(world, notifier, before, t)
    assert notifier.sent[-1]["uid"] == "arjun"
    assert notifier.sent[-1]["title"] == "Meera suggested a change ✏️"
    assert notifier.sent[-1]["body"] == "Meera added a note."


def test_removing_a_booked_stop_releases_the_table(world):
    handle_generate(world, "arjun", "arjun_meera", day(), NOW)
    lunch = _lunch(world)
    handle_book_stop(world, "meera", "arjun_meera", lunch["id"], NOW)
    before = _edit(world, "arjun", f"removed {lunch['name']}", NOW,
                   lambda d: d.__setitem__("stops", [s for s in d["stops"] if s["id"] != lunch["id"]]))
    _written(world, FakeNotifier(), before)
    assert world.day_outs["arjun_meera"]["bookings"][lunch["id"]]["status"] == "released"
    assert world.messages["arjun_meera"][-1]["text"].startswith(f"Released the table at {lunch['name']}")
