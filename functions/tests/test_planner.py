"""Phase 4: venue ranking, time slots, date invites, reminders."""
import json
import sys
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

import pytest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from fakes import FakeNotifier, InMemoryStore  # noqa: E402
from matching import MatchingError, handle_swipe  # noqa: E402
from planner import (  # noqa: E402
    bookable_days, due_reminders, format_slot, handle_propose, handle_reminders, handle_respond,
    is_valid_slot, rank_venues, score_venue, slots_for_day,
)

IST = ZoneInfo("Asia/Kolkata")
VENUES = json.loads((ROOT / "assets/data/venues_bengaluru.json").read_text(encoding="utf-8"))["venues"]
NOW = datetime(2026, 12, 4, 10, 0, tzinfo=IST)  # Friday 10:00 IST


def person(**kw):
    base = {"diet": "nonveg", "cuisines": [], "allergies": [], "budget": "1000_2500", "vibes": [],
            "lat": 12.97, "lon": 77.62}
    return {**base, **kw}


CAFE = {"name": "Test Cafe", "cuisines": ["cafe_bakery"], "vibes": ["cosy"], "dietOptions": ["veg", "egg", "nonveg"],
        "allergyFriendly": ["gluten"], "priceBand": "1000_2500", "rating": 4.6, "lat": 12.97, "lon": 77.62,
        "opens": "09:00", "closes": "22:00", "closedOn": [1], "tz": "Asia/Kolkata"}


# ------------------------------------------------------------------ scoring
def test_hard_filters_diet_and_allergies():
    assert score_venue(CAFE, person(diet="veg"), person()) is not None
    assert score_venue(CAFE, person(diet="jain"), person()) is None, "no Jain options"
    assert score_venue(CAFE, person(diet="vegan"), person()) is None
    assert score_venue(CAFE, person(allergies=["gluten"]), person()) is not None
    assert score_venue(CAFE, person(allergies=["nuts"]), person()) is None


def test_shared_tastes_beat_one_sided_ones():
    both = score_venue(CAFE, person(cuisines=["cafe_bakery"]), person(cuisines=["cafe_bakery", "thai"]))
    one = score_venue(CAFE, person(cuisines=["cafe_bakery"]), person(cuisines=["thai"]))
    none = score_venue(CAFE, person(cuisines=["thai"]), person(cuisines=["thai"]))
    assert both["cuisine"] == 1.0 and one["cuisine"] == 0.5 and none["cuisine"] == 0.0
    assert both["fit"] > one["fit"] > none["fit"]


def test_budget_distance_and_rating():
    near = score_venue(CAFE, person(), person())
    assert near["budget"] == 1.0 and near["distanceKm"] == 0.0 and near["distance"] == 1.0
    assert near["rating"] == pytest.approx(0.8)
    pricey = score_venue({**CAFE, "priceBand": "gt5000"}, person(budget="lt1000"), person(budget="1000_2500"))
    assert pricey["budget"] == pytest.approx((0.0 + 0.0) / 2)
    far = score_venue({**CAFE, "lat": 13.10}, person(), person())
    assert far["distanceKm"] > 14 and far["distance"] < 0.1


def test_ranking_real_sample_venues():
    a = person(diet="veg", cuisines=["italian", "south_indian"], vibes=["cosy"], budget="1000_2500")
    b = person(diet="nonveg", cuisines=["italian"], vibes=["cosy", "rooftop"], budget="2500_5000")
    ranked = rank_venues(VENUES, a, b)
    fits = [s["fit"] for _, s in ranked]
    assert fits == sorted(fits, reverse=True)
    assert all("veg" in v["dietOptions"] for v, _ in ranked)
    top, score = ranked[0]
    assert "italian" in top["cuisines"] and score["fit"] >= 80


def test_jain_and_nut_allergy_narrow_the_list():
    a = person(diet="jain", allergies=["nuts"])
    ranked = rank_venues(VENUES, a, person())
    assert ranked, "there must be something for a Jain diner with a nut allergy"
    assert all("jain" in v["dietOptions"] and "nuts" in v["allergyFriendly"] for v, _ in ranked)


# -------------------------------------------------------------------- slots
def test_slots_respect_hours_lead_time_and_closed_days():
    today = slots_for_day(CAFE, date(2026, 12, 4), NOW)
    local = [s.astimezone(IST) for s in today]
    assert local[0].strftime("%H:%M") == "12:00", "2 hours from 10:00"
    assert local[-1].strftime("%H:%M") == "21:00", "last slot an hour before closing"
    assert all(t.minute in (0, 30) for t in local)
    assert slots_for_day(CAFE, date(2026, 12, 7), NOW) == [], "closed Mondays"
    tomorrow = [s.astimezone(IST).strftime("%H:%M") for s in slots_for_day(CAFE, date(2026, 12, 5), NOW)]
    assert tomorrow[0] == "09:00" and len(tomorrow) == 25


def test_valid_slot_checks():
    ok = datetime(2026, 12, 5, 19, 30, tzinfo=IST)
    assert is_valid_slot(CAFE, ok, NOW)
    assert not is_valid_slot(CAFE, ok.replace(minute=15), NOW), "not on the half hour"
    assert not is_valid_slot(CAFE, datetime(2026, 12, 4, 11, 0, tzinfo=IST), NOW), "under 2 hours away"
    assert not is_valid_slot(CAFE, datetime(2026, 12, 5, 21, 30, tzinfo=IST), NOW), "too close to closing"
    assert not is_valid_slot(CAFE, datetime(2026, 12, 7, 19, 0, tzinfo=IST), NOW), "closed"
    assert not is_valid_slot(CAFE, datetime(2026, 12, 19, 19, 0, tzinfo=IST), NOW), "more than 2 weeks ahead"
    assert date(2026, 12, 7) not in bookable_days(CAFE, NOW) and len(bookable_days(CAFE, NOW)) == 12


def test_format_slot():
    assert format_slot(datetime(2026, 12, 5, 14, 0, tzinfo=timezone.utc)) == "Sat 5 Dec, 7:30 PM"


# -------------------------------------------------------------- invites
@pytest.fixture
def world():
    s = InMemoryStore()
    s.add_user("arjun", gender="man", wants=["women"], age=27, moon_longitude=113.59)
    s.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46)
    s.add_user("kabir", gender="man", wants=["women"], age=28, moon_longitude=50.0)
    handle_swipe(s, "arjun", "meera", "like")
    handle_swipe(s, "meera", "arjun", "like")
    s.venues["test-cafe"] = CAFE
    return s


def ms(dt):
    return int(dt.timestamp() * 1000)


SAT_730 = datetime(2026, 12, 5, 19, 30, tzinfo=IST)
SUN_1 = datetime(2026, 12, 6, 13, 0, tzinfo=IST)


def test_propose_creates_date_and_chat_card(world):
    out = handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)
    d = world.dates[out["dateId"]]
    assert d["status"] == "proposed" and d["proposedBy"] == "arjun" and d["users"] == ["arjun", "meera"]
    assert d["venue"]["name"] == "Test Cafe" and d["slot"] == SAT_730
    msg = world.messages["arjun_meera"][-1]
    assert msg["type"] == "date_invite" and msg["dateId"] == out["dateId"]
    assert msg["text"] == "Date invite: Test Cafe, Sat 5 Dec, 7:30 PM ✨"


@pytest.mark.parametrize("uid,pair,venue,slot,code", [
    ("kabir", "arjun_meera", "test-cafe", SAT_730, "permission-denied"),
    ("arjun", "nope", "test-cafe", SAT_730, "permission-denied"),
    ("arjun", "arjun_meera", "ghost", SAT_730, "not-found"),
    ("arjun", "arjun_meera", "test-cafe", SAT_730.replace(minute=10), "invalid-argument"),
    ("arjun", "arjun_meera", "test-cafe", "tomorrow", "invalid-argument"),
])
def test_propose_rejects(world, uid, pair, venue, slot, code):
    with pytest.raises(MatchingError) as e:
        handle_propose(world, uid, pair, venue, ms(slot) if isinstance(slot, datetime) else slot, NOW)
    assert e.value.code == code


def test_one_active_date_per_pair(world):
    handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)
    with pytest.raises(MatchingError) as e:
        handle_propose(world, "meera", "arjun_meera", "test-cafe", ms(SUN_1), NOW)
    assert e.value.code == "failed-precondition"


def test_accept_flow(world):
    date_id = handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)["dateId"]
    with pytest.raises(MatchingError):
        handle_respond(world, "arjun", date_id, "accept", None, NOW)  # can't accept your own invite
    assert handle_respond(world, "meera", date_id, "accept", None, NOW) == {"status": "accepted"}
    assert world.dates[date_id]["status"] == "accepted"
    assert world.messages["arjun_meera"][-1]["text"] == "Said yes! See you at Test Cafe, Sat 5 Dec, 7:30 PM 🎉"
    with pytest.raises(MatchingError):
        handle_respond(world, "meera", date_id, "decline", None, NOW)  # already answered


def test_counter_then_accept_and_cancel(world):
    date_id = handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)["dateId"]
    assert handle_respond(world, "meera", date_id, "counter", ms(SUN_1), NOW) == {"status": "proposed"}
    d = world.dates[date_id]
    assert d["slot"] == SUN_1 and d["proposedBy"] == "meera" and len(d["history"]) == 2
    assert world.messages["arjun_meera"][-1]["text"] == "Suggested another time: Sun 6 Dec, 1:00 PM"
    handle_respond(world, "arjun", date_id, "accept", None, NOW)
    handle_respond(world, "meera", date_id, "cancel", None, NOW)
    assert world.dates[date_id]["status"] == "cancelled"
    # Cancelled frees the pair to plan again
    handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)


def test_counter_needs_a_valid_different_time(world):
    date_id = handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)["dateId"]
    for bad in (ms(SAT_730), ms(datetime(2026, 12, 7, 13, 0, tzinfo=IST)), None):
        with pytest.raises(MatchingError) as e:
            handle_respond(world, "meera", date_id, "counter", bad, NOW)
        assert e.value.code == "invalid-argument"


def test_outsiders_and_expired_invites(world):
    date_id = handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)["dateId"]
    with pytest.raises(MatchingError) as e:
        handle_respond(world, "kabir", date_id, "accept", None, NOW)
    assert e.value.code == "not-found"
    with pytest.raises(MatchingError) as e:
        handle_respond(world, "meera", date_id, "accept", None, SAT_730 + timedelta(minutes=1))
    assert "expired" in e.value.message


# --------------------------------------------------------------- reminders
def test_due_reminders_windows():
    base = {"status": "accepted", "reminders": {}}
    now = datetime(2026, 12, 5, 9, 0, tzinfo=IST)
    dates = [
        ("tomorrow", {**base, "slot": now + timedelta(hours=23)}),
        ("soon", {**base, "slot": now + timedelta(hours=1, minutes=50)}),
        ("soon_sent", {**base, "slot": now + timedelta(hours=1), "reminders": {"2h": True}}),
        ("far", {**base, "slot": now + timedelta(hours=30)}),
        ("past", {**base, "slot": now - timedelta(minutes=5)}),
        ("proposed", {**base, "status": "proposed", "slot": now + timedelta(hours=3)}),
        ("day_sent", {**base, "slot": now + timedelta(hours=20), "reminders": {"24h": True}}),
    ]
    assert due_reminders(dates, now) == [("tomorrow", "24h"), ("soon", "2h")]


def test_reminders_push_to_both_and_are_sent_once(world):
    date_id = handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)["dateId"]
    handle_respond(world, "meera", date_id, "accept", None, NOW)
    notifier = FakeNotifier()
    eve = SAT_730 - timedelta(hours=20)
    assert handle_reminders(world, notifier, eve) == 1
    assert {n["uid"] for n in notifier.sent} == {"arjun", "meera"}
    assert notifier.sent[0]["title"] == "Date tomorrow ✨"
    assert "Test Cafe with Meera" in next(n["body"] for n in notifier.sent if n["uid"] == "arjun")
    assert handle_reminders(world, notifier, eve + timedelta(minutes=15)) == 0
    assert handle_reminders(world, notifier, SAT_730 - timedelta(hours=1)) == 1
    assert notifier.sent[-1]["title"] == "Your date is in 2 hours ✨"
