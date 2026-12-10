"""Phase 9: trust & safety."""
import base64
import os
import sys
from datetime import date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from fakes import FakeNotifier, InMemoryStore  # noqa: E402
from matching import MatchingError, handle_get_feed, handle_new_message, handle_refresh_ages, handle_swipe  # noqa: E402
from planner import handle_propose, handle_respond  # noqa: E402
from safety import account, birth, reports, verify  # noqa: E402
from safety.crypto import birthday_tag, is_sealed, load_key, seal, unseal  # noqa: E402
from safety.first_dates import first_date_problem  # noqa: E402
from safety.moderation import check_text  # noqa: E402
from safety.photos import handle_photo_uploaded, verdict  # noqa: E402

IST = ZoneInfo("Asia/Kolkata")
NOW = datetime(2026, 12, 7, 10, 0, tzinfo=IST)
KEY = load_key(base64.urlsafe_b64encode(bytes(range(32))).decode())
BIRTH = {"year": 1999, "month": 3, "day": 14, "hour": 10, "minute": 30, "timeUnknown": False,
         "place": {"name": "Bengaluru", "region": "Karnataka", "countryCode": "IN", "lat": 12.97, "lon": 77.59,
                   "tz": "Asia/Kolkata"}}
CAFE = {"name": "Test Cafe", "area": "Indiranagar", "cuisines": [], "vibes": [], "dietOptions": ["veg", "nonveg"],
        "allergyFriendly": [], "priceBand": "1000_2500", "rating": 4.5, "lat": 12.97, "lon": 77.64,
        "opens": "09:00", "closes": "22:00", "closedOn": [], "tz": "Asia/Kolkata", "public": True}


@pytest.fixture
def world():
    s = InMemoryStore()
    s.add_user("arjun", gender="man", wants=["women"], age=27, moon_longitude=113.59)
    s.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46)
    s.add_user("kabir", gender="man", wants=["women"], age=28, moon_longitude=50.0)
    s.add_user("rohan", gender="man", wants=["women"], age=29, moon_longitude=70.0)
    s.add_user("dev", gender="man", wants=["women"], age=30, moon_longitude=90.0)
    handle_swipe(s, "arjun", "meera", "like")
    handle_swipe(s, "meera", "arjun", "like")
    s.venues["test-cafe"] = CAFE
    return s


def ms(dt):
    return int(dt.timestamp() * 1000)


# ------------------------------------------------------------- birth data
def test_birth_is_sealed_and_bound_to_its_owner():
    doc = seal(BIRTH, KEY, "arjun")
    assert is_sealed(doc) and "1999" not in str(doc) and "Bengaluru" not in str(doc)
    assert unseal(doc, KEY, "arjun") == BIRTH
    with pytest.raises(Exception):
        unseal(doc, KEY, "meera")  # copied onto someone else: won't open
    with pytest.raises(Exception):
        unseal(doc, load_key(base64.urlsafe_b64encode(os.urandom(32)).decode()), "arjun")
    assert unseal({"year": 1990, "month": 1, "day": 2, "updatedAt": "x"}, KEY, "a") == {"year": 1990, "month": 1, "day": 2}


def test_save_and_read_back_birth(world):
    birth.handle_save_birth(world, "arjun", BIRTH, KEY)
    assert is_sealed(world.births["arjun"])
    assert birth.handle_get_my_birth(world, "arjun", KEY) == {"birth": BIRTH}
    assert birth.handle_get_my_birth(world, "meera", KEY) == {"birth": None}
    with pytest.raises(MatchingError):
        birth.handle_save_birth(world, "arjun", {**BIRTH, "month": 13}, KEY)
    birth.handle_delete_birth(world, "arjun")
    assert "arjun" not in world.births and world.profiles["arjun"]["kundliReady"] is False


def test_birthday_ages_with_encrypted_and_old_docs(world):
    birth.handle_save_birth(world, "arjun", {**BIRTH, "month": 12, "day": 4}, KEY)
    world.births["meera"] = {"year": 2000, "month": 12, "day": 4}  # before Phase 9
    assert handle_refresh_ages(world, date(2026, 12, 4), KEY) == 2
    assert world.profiles["arjun"]["age"] == 27 and world.profiles["meera"]["age"] == 26
    assert birthday_tag(12, 4, KEY) != birthday_tag(12, 5, KEY)


# ------------------------------------------------------------- moderation
@pytest.mark.parametrize("text,action,reasons", [
    ("hey, how was your weekend?", "ok", []),
    ("Let's meet at 7:30 at Bean & Bloom", "ok", []),
    ("I scored 9876 points lol", "ok", []),
    ("call me on 98765 43210", "warn", ["phone"]),
    ("my number is +91-9876543210", "warn", ["phone"]),
    ("pay me at asha.k@okaxis", "warn", ["upi"]),
    ("see www.example.com", "warn", ["link"]),
    ("can you send me 5000? it's urgent", "warn", ["money"]),
    ("I have a great crypto investment plan", "warn", ["money"]),
    ("you b1tch", "hide", ["abuse"]),
    ("chutiyaaaa", "hide", ["abuse"]),
    ("I'll kill you", "hide", ["abuse"]),
    ("send me nudes", "hide", ["abuse"]),
])
def test_text_checks(text, action, reasons):
    assert check_text(text) == {"action": action, "reasons": reasons}


def _send(world, sender, text, mid):
    msg = {"id": mid, "senderId": sender, "text": text, "type": "text"}
    world.messages.setdefault("arjun_meera", []).append(msg)
    notifier = FakeNotifier()
    out = handle_new_message(world, notifier, "arjun_meera", msg, mid, NOW)
    return out, notifier, msg


def test_abusive_messages_are_hidden_and_reported(world):
    out, notifier, msg = _send(world, "arjun", "you b1tch", "m1")
    assert out is None and notifier.sent == [], "no push, no preview"
    assert msg["hidden"] is True and msg["moderation"]["reasons"] == ["abuse"]
    assert msg["text"] == "", "the text leaves the chat"
    r = next(iter(world.reports.values()))
    assert (r["reporter"], r["target"], r["context"]["messageId"]) == ("system", "arjun", "m1")
    assert "you b1tch" in r["details"], "and is kept for the reviewer"


def test_risky_messages_carry_a_safety_tip(world):
    out, notifier, msg = _send(world, "arjun", "my upi is arjun@ybl, send 500", "m2")
    assert out == "meera" and notifier.sent
    assert msg["moderation"] == {"action": "warn", "reasons": ["money", "upi"]}
    assert "hidden" not in msg


def test_photo_safesearch():
    assert verdict({"adult": "VERY_UNLIKELY", "violence": "UNLIKELY", "racy": "POSSIBLE"}) == []
    assert verdict({"adult": "LIKELY"}) == ["nudity"]
    assert verdict({"racy": "LIKELY"}) == [], "a swimsuit photo is fine"
    assert verdict({"racy": "VERY_LIKELY", "violence": "VERY_LIKELY"}) == ["violence", "too revealing"]


def test_bad_photo_is_removed_and_explained(world):
    world.profiles["arjun"]["photos"] = ["https://x/o/users%2Farjun%2Fphotos%2Fa.jpg", "https://x/o/users/arjun/photos/b.jpg"]

    class Vision:
        def safe_search(self, uri):
            return {"adult": "VERY_LIKELY"} if uri.endswith("b.jpg") else {}

    assert handle_photo_uploaded(world, Vision(), "bkt", "users/arjun/photos/a.jpg", NOW) == []
    assert handle_photo_uploaded(world, Vision(), "bkt", "users/arjun/photos/b.jpg", NOW) == ["nudity"]
    assert world.profiles["arjun"]["photos"] == ["https://x/o/users%2Farjun%2Fphotos%2Fa.jpg"]
    assert world.notices["arjun"][0]["kind"] == "photo_removed"
    assert handle_photo_uploaded(world, Vision(), "bkt", "verifications/arjun/x.jpg", NOW) == [], "not a profile photo"

    class Down:
        def safe_search(self, uri):
            raise RuntimeError("Vision API disabled")

    assert handle_photo_uploaded(world, Down(), "bkt", "users/arjun/photos/c.jpg", NOW) == [], "never blocks uploads"


# --------------------------------------------------------- report & block
def test_block_ends_the_match_both_ways(world):
    d = handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(NOW + timedelta(days=2, hours=9)), NOW)["dateId"]
    reports.handle_block(world, "meera", "arjun", NOW)
    assert world.pairs["arjun_meera"]["closed"] is True and world.pairs["arjun_meera"]["closedBy"] == "meera"
    assert world.dates[d]["status"] == "cancelled"
    assert "arjun" in world.blocked_ids("meera") and "meera" in world.blocked_ids("arjun")
    assert handle_new_message(world, FakeNotifier(), "arjun_meera", {"senderId": "arjun", "text": "hi"}, "m", NOW) is None
    with pytest.raises(MatchingError):
        handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(NOW + timedelta(days=3, hours=9)), NOW)

    reports.handle_unblock(world, "arjun", "meera")
    assert "meera" in world.blocked_ids("arjun"), "only the person who blocked can undo it"
    reports.handle_unblock(world, "meera", "arjun")
    assert "arjun" not in world.blocked_ids("meera")
    assert world.pairs["arjun_meera"]["closed"] is True, "the old chat stays closed"


def test_report_blocks_and_three_reporters_pause_a_profile(world):
    out = reports.handle_report(world, "meera", "dev", "harassment", "rude", {"screen": "chat"}, None, NOW)
    assert out["ok"] and "dev" in world.blocked_ids("meera")
    reports.handle_report(world, "arjun", "dev", "scam", "", None, False, NOW)
    assert "dev" not in world.blocked_ids("arjun"), "reporting without blocking is allowed"
    assert not world.profiles["dev"].get("suspended")
    reports.handle_report(world, "kabir", "dev", "fake_profile", "", None, None, NOW)
    assert world.profiles["dev"]["suspended"] is True
    with pytest.raises(MatchingError) as e:
        handle_swipe(world, "meera", "dev", "like")
    assert e.value.code == "not-found"


def test_underage_reports_pause_straight_away(world):
    reports.handle_report(world, "meera", "rohan", "underage", "", None, None, NOW)
    assert world.profiles["rohan"]["suspended"] is True
    assert handle_get_feed(world, "rohan")["status"] == "paused"


def test_report_checks(world):
    for target, reason in [("arjun", "harassment"), ("nobody", "harassment"), ("dev", "meh")]:
        with pytest.raises(MatchingError):
            reports.handle_report(world, "arjun", target, reason, "", None, None, NOW)
    with pytest.raises(MatchingError):
        reports.handle_report(world, "arjun", "dev", "other", "x" * 1001, None, None, NOW)


# ------------------------------------------------------------ verification
def test_selfie_verification(world):
    start = verify.handle_start(world, "arjun", NOW)
    assert start["pose"] in verify.POSES and start["uploadPath"] == f"verifications/arjun/{start['requestId']}.jpg"
    with pytest.raises(MatchingError):
        verify.handle_submit(world, "arjun", start["requestId"], NOW), "no upload yet"
    world.files.add(start["uploadPath"])
    with pytest.raises(MatchingError):
        verify.handle_submit(world, "arjun", "someone-elses-id", NOW)
    assert verify.handle_submit(world, "arjun", start["requestId"], NOW) == {"status": "pending"}
    with pytest.raises(MatchingError):
        verify.handle_start(world, "arjun", NOW), "already waiting"

    verify.handle_review(world, "arjun", False, "the pose doesn't match", "admin", NOW)
    assert not world.profiles["arjun"].get("verified")
    with pytest.raises(MatchingError):
        verify.handle_start(world, "arjun", NOW + timedelta(minutes=10)), "wait an hour"
    again = verify.handle_start(world, "arjun", NOW + timedelta(hours=2))
    world.files.add(again["uploadPath"])
    verify.handle_submit(world, "arjun", again["requestId"], NOW)
    verify.handle_review(world, "arjun", True, "", "admin", NOW)
    assert world.profiles["arjun"]["verified"] is True
    assert not any(f.startswith("verifications/arjun/") for f in world.files), "selfies are deleted once checked"
    assert "verified" in world.notices["arjun"][-1]["text"]
    assert verify.handle_start(world, "arjun", NOW) == {"status": "approved"}


# --------------------------------------------------------- first dates
def test_first_dates_only_at_public_places(world):
    assert first_date_problem({"public": True}, {}) is None
    assert first_date_problem({}, {}) is None, "venues are public unless marked otherwise"
    assert "public places" in first_date_problem({"public": False}, {})
    assert "partner" in first_date_problem({"public": True}, {"firstDatePartnerOnly": True})
    assert first_date_problem({"public": True, "partner": True}, {"firstDatePartnerOnly": True}) is None

    world.venues["home"] = {**CAFE, "name": "My flat", "public": False}
    slot = ms(NOW + timedelta(days=2, hours=9))
    with pytest.raises(MatchingError) as e:
        handle_propose(world, "arjun", "arjun_meera", "home", slot, NOW)
    assert "public places" in e.value.message
    world.safety_config = {"firstDatePartnerOnly": True}
    with pytest.raises(MatchingError):
        handle_propose(world, "arjun", "arjun_meera", "test-cafe", slot, NOW)
    world.pairs["arjun_meera"]["dayOutUnlocked"] = True
    assert handle_propose(world, "arjun", "arjun_meera", "test-cafe", slot, NOW)["dateId"], "after the first date: anywhere"


# --------------------------------------------------------------- DPDP
def test_export_my_data(world):
    birth.handle_save_birth(world, "arjun", BIRTH, KEY)
    _send(world, "arjun", "hello Meera", "m1")
    reports.handle_report(world, "arjun", "dev", "scam", "", None, False, NOW)
    out = account.handle_export(world, "arjun", KEY)
    assert out["profile"]["name"] == "Arjun" and out["birthDetails"] == BIRTH
    assert out["matches"][0]["with"] == "Meera"
    assert out["messagesYouSent"] == [{"pairId": "arjun_meera", "text": "hello Meera"}]
    assert out["reportsYouMade"][0]["reason"] == "scam"
    assert "target" not in out["reportsYouMade"][0]
    assert account.handle_export(world, "arjun", None)["birthDetails"] is None, "no key, no birth details"


def test_delete_my_account(world):
    birth.handle_save_birth(world, "arjun", BIRTH, KEY)
    world.files |= {"users/arjun/photos/a.jpg", "verifications/arjun/x.jpg", "users/meera/photos/m.jpg"}
    d = handle_propose(world, "arjun", "arjun_meera", "test-cafe", ms(NOW + timedelta(days=2, hours=9)), NOW)["dateId"]
    handle_respond(world, "meera", d, "accept", None, NOW)
    _send(world, "arjun", "hello Meera", "m1")
    reports.handle_report(world, "arjun", "dev", "scam", "", None, False, NOW)
    reports.handle_report(world, "meera", "arjun", "other", "", None, False, NOW)

    with pytest.raises(MatchingError):
        account.handle_delete_account(world, "arjun", "delete", NOW)
    assert account.handle_delete_account(world, "arjun", "DELETE", NOW) == {"ok": True}

    assert "arjun" not in world.profiles and "arjun" not in world.births
    assert world.pairs["arjun_meera"]["closed"] and world.pairs["arjun_meera"]["people"]["arjun"]["name"] == "Deleted user"
    assert world.dates[d]["status"] == "cancelled"
    assert all(m.get("text") != "hello Meera" for m in world.messages["arjun_meera"])
    assert world.files == {"users/meera/photos/m.jpg"}
    assert world.deleted_auth == ["arjun"]
    reporters = {r["reporter"] for r in world.reports.values()}
    assert "arjun" not in reporters and "meera" in reporters, "reports about them are kept, theirs anonymised"
