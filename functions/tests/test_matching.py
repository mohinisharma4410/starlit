"""Phase 2 matching: eligibility, ranking, swipes, mutual likes, birthdays."""
import sys
from datetime import date
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from fakes import InMemoryStore  # noqa: E402
from matching import MatchingError, handle_get_feed, handle_refresh_ages, handle_swipe  # noqa: E402
from matching.feed import birthdays_to_refresh, haversine_km, shared_interests  # noqa: E402


@pytest.fixture
def store():
    s = InMemoryStore()
    s.add_user("arjun", gender="man", wants=["women"], age=27, moon_longitude=113.59,
               foodPrefs={"cuisines": ["italian", "south_indian"]}, datePrefs={"vibes": ["rooftop"]},
               littleThings={"hobbies": ["trekking", "music"]})
    return s


def feed_uids(store, uid="arjun"):
    return [c["uid"] for c in handle_get_feed(store, uid)["candidates"]]


# --------------------------------------------------------------- eligibility
def test_gender_preferences_must_match_both_ways(store):
    store.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46)
    store.add_user("riya", gender="woman", wants=["women"], age=25, moon_longitude=90.0)   # doesn't want men
    store.add_user("kabir", gender="man", wants=["women"], age=28, moon_longitude=50.0)    # Arjun wants women
    store.add_user("sam", gender="nonbinary", wants=["everyone"], age=27, moon_longitude=10.0)  # not in "women"
    assert feed_uids(store) == ["meera"]


def test_everyone_includes_nonbinary(store):
    store.add_user("alex", gender="nonbinary", wants=["everyone"], age=27, moon_longitude=10.0)
    store.add_user("nisha", gender="woman", wants=["everyone"], age=26, moon_longitude=200.0)
    assert sorted(feed_uids(store, "alex")) == ["nisha"]  # Arjun wants women only, so not Alex


def test_age_ranges_apply_both_ways(store):
    store.profiles["arjun"].update(ageMin=24, ageMax=30)
    store.add_user("too_young", gender="woman", wants=["men"], age=22, moon_longitude=100.0)
    store.add_user("picky", gender="woman", wants=["men"], age=26, moon_longitude=100.0, age_min=30, age_max=40)
    store.add_user("fits", gender="woman", wants=["men"], age=26, moon_longitude=100.0)
    assert feed_uids(store) == ["fits"]
    assert store.queries[-1][1:3] == (24, 30), "the database query already narrows by age"


def test_distance_uses_the_smaller_radius(store):
    # Mumbai is ~120 km from Pune
    store.add_user("mumbai_far", gender="woman", wants=["men"], age=26, moon_longitude=100.0,
                   lat=19.076, lon=72.8777, city="Mumbai", radius=200)
    store.profiles["arjun"]["maxDistanceKm"] = 100
    assert feed_uids(store) == []
    store.profiles["arjun"]["maxDistanceKm"] = 150
    assert feed_uids(store) == ["mumbai_far"]
    store.profiles["mumbai_far"]["maxDistanceKm"] = 50
    assert feed_uids(store) == []


def test_haversine_is_sane():
    pune, mumbai = {"lat": 18.52, "lon": 73.86}, {"lat": 19.076, "lon": 72.8777}
    assert 115 < haversine_km(pune, mumbai) < 125
    assert haversine_km(pune, None) is None


def test_not_ready_swiped_and_blocked_people_are_hidden(store):
    store.add_user("pending", gender="woman", wants=["men"], age=26, moon_longitude=100.0, ready=False)
    store.add_user("swiped", gender="woman", wants=["men"], age=26, moon_longitude=100.0)
    store.add_user("blocked", gender="woman", wants=["men"], age=26, moon_longitude=100.0)
    store.add_user("visible", gender="woman", wants=["men"], age=26, moon_longitude=100.0)
    store.swipes["arjun"] = {"swiped": {"action": "pass"}}
    store.blocks["arjun"] = {"blocked"}
    assert feed_uids(store) == ["visible"]


# ------------------------------------------------------------------ ranking
def test_feed_sorted_by_percent_then_distance(store):
    for i, lon in enumerate([90.89, 108.46, 4.74, 167.09, 213.36, 256.97, 290.44, 350.3]):
        store.add_user(f"w{i}", gender="woman", wants=["men"], age=26, moon_longitude=lon)
    feed = handle_get_feed(store, "arjun")["candidates"]
    percents = [c["percent"] for c in feed]
    assert percents == sorted(percents, reverse=True)
    assert feed[0]["uid"] == "w0" and feed[0]["percent"] == 79  # same as the Phase 0 demo (Ananya)


def test_card_contains_only_public_fields(store):
    store.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46,
                   foodPrefs={"cuisines": ["italian", "thai"]}, datePrefs={"vibes": ["rooftop", "cosy"]},
                   littleThings={"hobbies": ["music"]})
    card = handle_get_feed(store, "arjun")["candidates"][0]
    assert set(card) == {"uid", "name", "age", "city", "distanceKm", "photos", "bio", "percent", "tag",
                         "emoji", "line", "highlights", "breakdown", "shared", "verified"}
    assert card["shared"] == {"cuisines": ["italian"], "vibes": ["rooftop"], "hobbies": ["music"]}
    text = str(card).lower()
    for secret in ("nakshatra", "rashi", "pada", "manglik", "guna", "birth"):
        assert secret not in text


def test_shared_interests_ignore_none():
    a = {"littleThings": {"hobbies": ["none", "music"]}}
    assert shared_interests(a, a)["hobbies"] == ["music"]


def test_stars_pending_and_unfinished_profiles(store):
    store.profiles["arjun"]["kundliReady"] = False
    assert handle_get_feed(store, "arjun") == {"status": "stars_pending", "candidates": []}
    store.profiles["arjun"]["onboardingComplete"] = False
    with pytest.raises(MatchingError) as e:
        handle_get_feed(store, "arjun")
    assert e.value.code == "failed-precondition"


# ------------------------------------------------------------------- swipes
def test_like_then_like_back_creates_one_pair(store):
    store.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46, photos=["p1"])
    assert handle_swipe(store, "arjun", "meera", "like") == {"matched": False, "pairId": None}
    assert "meera" not in feed_uids(store), "swiped people leave the feed"
    result = handle_swipe(store, "meera", "arjun", "like")
    assert result == {"matched": True, "pairId": "arjun_meera"}
    pair = store.pairs["arjun_meera"]
    assert pair["users"] == ["arjun", "meera"]
    assert pair["people"]["meera"] == {"name": "Meera", "photo": "p1", "verified": False}
    assert pair["matchPercent"] == 78 and pair["dayOutUnlocked"] is False
    # Liking again is idempotent
    assert handle_swipe(store, "arjun", "meera", "like")["pairId"] == "arjun_meera"
    assert len(store.pairs) == 1


def test_pass_never_matches(store):
    store.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46)
    handle_swipe(store, "meera", "arjun", "like")
    assert handle_swipe(store, "arjun", "meera", "pass")["matched"] is False
    assert store.pairs == {}


@pytest.mark.parametrize("target,action,code", [
    ("meera", "superlike", "invalid-argument"),
    ("arjun", "like", "invalid-argument"),
    ("ghost", "like", "not-found"),
    ("riya", "like", "permission-denied"),   # not a mutual fit: can't like via the API
])
def test_swipe_rejects_bad_requests(store, target, action, code):
    store.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46)
    store.add_user("riya", gender="woman", wants=["women"], age=25, moon_longitude=90.0)
    with pytest.raises(MatchingError) as e:
        handle_swipe(store, "arjun", target, action)
    assert e.value.code == code


# ---------------------------------------------------------------- birthdays
def test_birthday_refresh(store):
    store.births = {"arjun": {"year": 1999, "month": 12, "day": 4}, "x": {"year": 2000, "month": 1, "day": 1}}
    store.profiles["x"] = {"age": 25}
    assert handle_refresh_ages(store, date(2026, 12, 4)) == 1
    assert store.profiles["arjun"]["age"] == 27 and store.profiles["x"]["age"] == 25


def test_leap_day_birthdays():
    assert birthdays_to_refresh(date(2027, 3, 1)) == [(3, 1), (2, 29)]
    assert birthdays_to_refresh(date(2028, 3, 1)) == [(3, 1)]
    assert birthdays_to_refresh(date(2028, 2, 29)) == [(2, 29)]


def test_feed_pages_by_cursor_and_survives_swipes(store):
    for i in range(12):
        store.add_user(f"w{i:02d}", gender="woman", wants=["men"], age=24 + i % 6, moon_longitude=(i * 29.7) % 360)
    whole = feed_uids(store)
    assert len(whole) >= 12

    first = handle_get_feed(store, "arjun", page_size=5)
    assert [c["uid"] for c in first["candidates"]] == whole[:5]
    assert first["next"]["uid"] == whole[4]

    # Swiping the whole first page must not make page two skip anyone.
    for uid in whole[:5]:
        handle_swipe(store, "arjun", uid, "pass")
    second = handle_get_feed(store, "arjun", page_size=5, after=first["next"])
    assert [c["uid"] for c in second["candidates"]] == whole[5:10]

    pages, after = [], None
    while True:
        page = handle_get_feed(store, "arjun", page_size=4, after=after)
        pages += [c["uid"] for c in page["candidates"]]
        after = page["next"]
        if after is None:
            break
    assert pages == whole[5:], "every remaining card once, in order, then next is null"


@pytest.mark.parametrize("kwargs", [{"page_size": 0}, {"page_size": 51}, {"page_size": True},
                                    {"page_size": 5, "after": "x"}, {"page_size": 5, "after": {"uid": "a"}}])
def test_feed_paging_rejects_bad_requests(store, kwargs):
    with pytest.raises(MatchingError):
        handle_get_feed(store, "arjun", **kwargs)
