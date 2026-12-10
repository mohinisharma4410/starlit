"""The ready-made demo accounts (tools/seed/seed_demo_accounts.py) work with the real server logic."""
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))
sys.path.insert(0, str(ROOT / "functions" / "tests"))
sys.path.insert(0, str(ROOT / "tools" / "seed"))

from fakes import FakeNotifier, InMemoryStore  # noqa: E402
from itinerary import handle_book_stop, handle_generate  # noqa: E402
from matching import MatchingError, handle_get_feed, handle_new_message  # noqa: E402
from planner import handle_confirm_met, handle_propose  # noqa: E402
from seed_demo_accounts import ACCOUNTS, FIRST_DATE, SECOND_DATE, build  # noqa: E402
from shop import handle_place_order  # noqa: E402

NOW = datetime(2026, 12, 7, 4, 30, tzinfo=timezone.utc)   # Monday 10:00 IST
PAIR = "demo_asha_demo_karan"
SHOP = json.loads((ROOT / "assets/data/shop_bengaluru.json").read_text(encoding="utf-8"))["items"]
VENUES = json.loads((ROOT / "assets/data/venues_bengaluru.json").read_text(encoding="utf-8"))["venues"]
ACTIVITIES = json.loads((ROOT / "assets/data/activities_bengaluru.json").read_text(encoding="utf-8"))["activities"]


@pytest.fixture
def docs():
    return build(NOW)


@pytest.fixture
def store(docs):
    """The demo documents loaded into the in-memory store, as Firestore would hold them."""
    s = InMemoryStore()
    for path, data in docs.items():
        parts = path.split("/")
        if parts[0] == "users" and len(parts) == 2:
            s.profiles[parts[1]] = dict(data)
        elif parts[0] == "users" and parts[2:] == ["private", "kundli"]:
            s.kundlis[parts[1]] = dict(data)
        elif parts[0] == "users" and parts[2:] == ["private", "birth"]:
            s.births[parts[1]] = dict(data)
        elif parts[0] == "swipes":
            s.swipes.setdefault(parts[1], {})[parts[3]] = dict(data)
        elif parts[0] == "pairs":
            s.pairs[parts[1]] = dict(data)
        elif parts[0] == "dates":
            s.dates[parts[1]] = dict(data)
        elif parts[0] == "chats":
            s.messages.setdefault(parts[1], []).append(dict(data))
        elif parts[0] == "dayOuts":
            s.day_outs[parts[1]] = dict(data)
    for v in VENUES:
        s.venues[v["id"]] = {k: x for k, x in v.items() if k != "id"}
    for a in ACTIVITIES:
        s.activities[a["id"]] = {k: x for k, x in a.items() if k != "id"}
    s.shop = {i["id"]: i for i in SHOP}
    return s


def test_two_accounts_with_known_numbers():
    assert [(a["uid"], a["phone"]) for a in ACCOUNTS] == [("demo_asha", "+919999900001"), ("demo_karan", "+919999900002")]


def test_profiles_only_use_fields_the_app_may_write(docs):
    allowed = {"name", "gender", "interestedIn", "bio", "photos", "age", "foodPrefs", "datePrefs", "littleThings",
               "city", "maxDistanceKm", "ageMin", "ageMax", "onboardingStep", "onboardingComplete", "kundliReady",
               "createdAt", "updatedAt"}
    for a in ACCOUNTS:
        assert set(docs[f"users/{a['uid']}"]) <= allowed, "otherwise editing the profile would be refused"


def test_matched_with_day_out_unlocked_and_a_plan_ready(store):
    pair = store.pairs[PAIR]
    assert pair["users"] == ["demo_asha", "demo_karan"] and pair["dayOutUnlocked"] and pair["firstDateId"] == FIRST_DATE
    assert isinstance(pair["matchPercent"], int)
    assert store.dates[FIRST_DATE]["status"] == "completed"
    plan = store.day_outs[PAIR]
    assert plan["stops"] and plan["lastChange"]["by"] == "demo_karan"
    assert pair["lastMessage"] == store.messages[PAIR][-1]["text"]


def test_they_dont_see_each_other_in_the_feed_again(store):
    feed = handle_get_feed(store, "demo_asha")
    assert feed["status"] == "ok"
    assert "demo_karan" not in {c["uid"] for c in feed["candidates"]}


def test_seeded_history_sends_no_pushes(store):
    notifier = FakeNotifier()
    assert handle_new_message(store, notifier, PAIR, store.messages[PAIR][0]) is None
    assert notifier.sent == []


def test_everything_still_works_from_here(store):
    # Day Out: book a table on the ready plan, then make a new one.
    food = next(s for s in store.day_outs[PAIR]["stops"] if s["kind"] == "food")
    assert handle_book_stop(store, "demo_asha", PAIR, food["id"], NOW)["slotMinute"] % 30 == 0
    inputs = dict(store.day_outs[PAIR]["inputs"], mood="adventurous")
    assert handle_generate(store, "demo_karan", PAIR, inputs, NOW)["version"] == 3

    # The first date is done (asking again is harmless); one new date at a time.
    assert handle_confirm_met(store, "demo_asha", FIRST_DATE, True, None, NOW)["status"] == "completed"
    if SECOND_DATE in store.dates:
        with pytest.raises(MatchingError) as e:
            handle_propose(store, "demo_asha", PAIR, food["refId"], int(NOW.timestamp() * 1000), NOW)
        assert e.value.code in ("failed-precondition", "invalid-argument")

        # Flowers & chocolates for the second date: Asha loves sunflowers.
        sunflower = next(i for i in SHOP if "sunflower" in i["id"])
        out = handle_place_order(store, "demo_karan", SECOND_DATE, [{"itemId": sunflower["id"], "qty": 1}], "For you", NOW)
        assert out["total"] > 0
