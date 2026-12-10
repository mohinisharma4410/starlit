"""Phase 6: first-date check-in and Day Out unlock."""
import sys
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from fakes import FakeNotifier, InMemoryStore  # noqa: E402
from matching import MatchingError, handle_swipe  # noqa: E402
from planner import due_reminders, handle_confirm_met, handle_propose, handle_reminders, handle_respond  # noqa: E402

IST = ZoneInfo("Asia/Kolkata")
NOW = datetime(2026, 12, 4, 10, 0, tzinfo=IST)
SAT_730 = datetime(2026, 12, 5, 19, 30, tzinfo=IST)
AFTER = SAT_730 + timedelta(hours=3)
CAFE = {"name": "Test Cafe", "area": "Indiranagar", "cuisines": [], "vibes": [], "dietOptions": ["veg", "nonveg"],
        "allergyFriendly": [], "priceBand": "1000_2500", "rating": 4.5, "lat": 12.97, "lon": 77.64,
        "opens": "09:00", "closes": "22:00", "closedOn": [], "tz": "Asia/Kolkata"}


def ms(dt):
    return int(dt.timestamp() * 1000)


@pytest.fixture
def world():
    s = InMemoryStore()
    s.add_user("arjun", gender="man", wants=["women"], age=27, moon_longitude=113.59)
    s.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46)
    s.add_user("kabir", gender="man", wants=["women"], age=28, moon_longitude=50.0)
    handle_swipe(s, "arjun", "meera", "like")
    handle_swipe(s, "meera", "arjun", "like")
    s.venues["test-cafe"] = CAFE
    s.date_id = handle_propose(s, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)["dateId"]
    handle_respond(s, "meera", s.date_id, "accept", None, NOW)
    return s


def test_both_say_we_met_unlocks_day_out(world):
    assert handle_confirm_met(world, "arjun", world.date_id, True, None, AFTER) == {
        "status": "waiting", "dayOutUnlocked": False}
    assert world.pairs["arjun_meera"]["dayOutUnlocked"] is False
    assert handle_confirm_met(world, "meera", world.date_id, True, None, AFTER) == {
        "status": "completed", "dayOutUnlocked": True}

    d, pair = world.dates[world.date_id], world.pairs["arjun_meera"]
    assert d["status"] == "completed" and d["metConfirmations"] == {"arjun": True, "meera": True}
    assert pair["dayOutUnlocked"] is True and pair["firstDateId"] == world.date_id
    assert world.messages["arjun_meera"][-1]["text"] == "You both said you met 💕 Day Out is unlocked 🗺️"


def test_answering_again_after_completion_is_harmless(world):
    handle_confirm_met(world, "arjun", world.date_id, True, None, AFTER)
    handle_confirm_met(world, "meera", world.date_id, True, None, AFTER)
    n = len(world.messages["arjun_meera"])
    assert handle_confirm_met(world, "arjun", world.date_id, True, None, AFTER)["status"] == "completed"
    assert len(world.messages["arjun_meera"]) == n


def test_it_didnt_happen_means_missed_and_no_unlock(world):
    handle_confirm_met(world, "arjun", world.date_id, True, None, AFTER)
    assert handle_confirm_met(world, "meera", world.date_id, False, None, AFTER)["status"] == "missed"
    assert world.dates[world.date_id]["status"] == "missed"
    assert world.pairs["arjun_meera"]["dayOutUnlocked"] is False
    with pytest.raises(MatchingError):
        handle_confirm_met(world, "arjun", world.date_id, True, None, AFTER)


def test_first_date_stays_the_first(world):
    handle_confirm_met(world, "arjun", world.date_id, True, None, AFTER)
    handle_confirm_met(world, "meera", world.date_id, True, None, AFTER)
    world.unlock_day_out("arjun_meera", "a-later-date", AFTER + timedelta(days=10))
    assert world.pairs["arjun_meera"]["firstDateId"] == world.date_id


@pytest.mark.parametrize("uid,met,when,code", [
    ("kabir", True, AFTER, "not-found"),
    ("arjun", "yes", AFTER, "invalid-argument"),
    ("arjun", True, SAT_730 - timedelta(minutes=1), "failed-precondition"),   # not started yet
    ("arjun", True, SAT_730 + timedelta(days=8), "failed-precondition"),      # window closed
])
def test_check_in_rules(world, uid, met, when, code):
    with pytest.raises(MatchingError) as e:
        handle_confirm_met(world, uid, world.date_id, met, None, when)
    assert e.value.code == code


def test_only_accepted_dates_can_be_checked_in(world):
    other = InMemoryStore()
    other.add_user("a", gender="man", wants=["women"], age=27, moon_longitude=113.59)
    other.add_user("b", gender="woman", wants=["men"], age=26, moon_longitude=108.46)
    handle_swipe(other, "a", "b", "like")
    handle_swipe(other, "b", "a", "like")
    other.venues["test-cafe"] = CAFE
    date_id = handle_propose(other, "a", "a_b", "test-cafe", ms(SAT_730), NOW)["dateId"]  # never accepted
    with pytest.raises(MatchingError) as e:
        handle_confirm_met(other, "b", date_id, True, None, AFTER)
    assert e.value.code == "failed-precondition"


def test_feedback_is_private_and_validated(world):
    fb = {"venueRating": 5, "wouldGoAgain": True, "note": "  Great coffee  "}
    handle_confirm_met(world, "arjun", world.date_id, True, fb, AFTER)
    saved = world.feedback[f"{world.date_id}_arjun"]
    assert saved["venueRating"] == 5 and saved["note"] == "Great coffee" and saved["venueId"] == "test-cafe"
    assert all("coffee" not in m["text"].lower() for m in world.messages["arjun_meera"]), "never posted to the chat"
    handle_confirm_met(world, "meera", world.date_id, True, {}, AFTER)
    assert f"{world.date_id}_meera" not in world.feedback, "empty feedback isn't stored"

    for bad in ({"venueRating": 6}, {"venueRating": True}, {"wouldGoAgain": "yes"}, {"note": "x" * 301}, {"spam": 1}, "5"):
        s = InMemoryStore()
        s.__dict__.update({k: v for k, v in world.__dict__.items()})
        s.dates = {world.date_id: {**world.dates[world.date_id], "status": "accepted", "metConfirmations": {}}}
        with pytest.raises(MatchingError) as e:
            handle_confirm_met(s, "arjun", world.date_id, True, bad, AFTER)
        assert e.value.code == "invalid-argument"


def test_after_date_push_goes_only_to_people_who_havent_answered(world):
    d = world.dates[world.date_id]
    assert due_reminders([(world.date_id, d)], SAT_730 + timedelta(hours=1)) == [], "not yet"
    assert due_reminders([(world.date_id, d)], AFTER) == [(world.date_id, "after")]
    assert due_reminders([(world.date_id, d)], SAT_730 + timedelta(days=8)) == [], "window closed"

    handle_confirm_met(world, "arjun", world.date_id, True, None, SAT_730 + timedelta(hours=1))
    notifier = FakeNotifier()
    assert handle_reminders(world, notifier, AFTER) == 1
    assert [n["uid"] for n in notifier.sent] == ["meera"]
    assert notifier.sent[0]["title"] == "How did it go? 💕"
    assert "Did you and Arjun meet at Test Cafe?" in notifier.sent[0]["body"]
    assert handle_reminders(world, notifier, AFTER + timedelta(minutes=15)) == 0, "sent once"


def test_completed_dates_get_no_check_in_push(world):
    handle_confirm_met(world, "arjun", world.date_id, True, None, AFTER)
    handle_confirm_met(world, "meera", world.date_id, True, None, AFTER)
    assert due_reminders([(world.date_id, world.dates[world.date_id])], AFTER) == []
