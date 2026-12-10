"""Phase 5: flowers & chocolates picks and surprise orders."""
import json
import sys
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import pytest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from fakes import InMemoryStore  # noqa: E402
from matching import MatchingError, handle_swipe  # noqa: E402
from planner import handle_propose, handle_respond  # noqa: E402
from shop import handle_place_order, is_safe_for, pick_gifts, recipient_of  # noqa: E402

IST = ZoneInfo("Asia/Kolkata")
ITEMS = json.loads((ROOT / "assets/data/shop_bengaluru.json").read_text(encoding="utf-8"))["items"]
BY_ID = {i["id"]: i for i in ITEMS}
NOW = datetime(2026, 12, 4, 10, 0, tzinfo=IST)
SAT_730 = datetime(2026, 12, 5, 19, 30, tzinfo=IST)
CAFE = {"name": "Test Cafe", "area": "Indiranagar", "cuisines": ["cafe_bakery"], "vibes": [], "dietOptions": ["veg", "nonveg"],
        "allergyFriendly": [], "priceBand": "1000_2500", "rating": 4.5, "lat": 12.97, "lon": 77.64,
        "opens": "09:00", "closes": "22:00", "closedOn": [], "tz": "Asia/Kolkata"}


def ms(dt):
    return int(dt.timestamp() * 1000)


# ------------------------------------------------------------------- picks
def test_catalogue_shape():
    assert len([i for i in ITEMS if i["type"] == "flower"]) == 12
    assert len([i for i in ITEMS if i["type"] == "chocolate"]) == 12
    assert all(i["sample"] for i in ITEMS)


def test_favourites_first_then_cheaper():
    picks = pick_gifts(ITEMS, {"flowers": ["sunflowers"], "chocolates": ["dark"], "allergies": [], "diet": "nonveg"})
    assert picks["flowers"][:2] == ["sunflower-sunshine", "sunflower-rose-mix"]
    assert picks["flowers"][2] == "seasonal-mixed", "mixed bouquets come next"
    assert picks["chocolates"][0] == "dark-70-duo"
    assert set(picks["matched"]["sunflower-rose-mix"]) == {"sunflowers"}
    assert len(picks["flowers"]) == 12 and len(picks["chocolates"]) == 12


def test_not_into_it_means_nothing_suggested():
    picks = pick_gifts(ITEMS, {"flowers": ["none"], "chocolates": ["milk"], "allergies": [], "diet": None})
    assert picks["flowers"] == [] and picks["flowersNote"] == "not_into"
    assert picks["chocolates"][0] in ("milk-hearts", "gf-milk-minis")


def test_allergies_and_diet_are_hard_rules():
    nut_allergy = pick_gifts(ITEMS, {"flowers": [], "chocolates": ["hazelnut"], "allergies": ["nuts"], "diet": None})
    assert not any("nuts" in BY_ID[i]["contains"] for i in nut_allergy["chocolates"])
    assert "hazelnut-praline" not in nut_allergy["chocolates"]
    assert nut_allergy["flowersNote"] == "no_favourites"

    vegan = pick_gifts(ITEMS, {"flowers": [], "chocolates": ["dark"], "allergies": [], "diet": "vegan"})
    assert set(vegan["chocolates"]) == {"dark-70-duo", "dark-orange-thins", "vegan-almond-rocks"}

    jain = pick_gifts(ITEMS, {"flowers": [], "chocolates": ["caramel"], "allergies": [], "diet": "jain"})
    assert "caramel-brownie-bites" not in jain["chocolates"], "contains egg"
    assert jain["chocolates"][0] == "sea-salt-caramel"

    assert is_safe_for(BY_ID["classic-red-roses"], {"allergies": ["nuts"], "diet": "vegan"}), "flowers are always fine"


def test_recipient_from_profile():
    r = recipient_of({"littleThings": {"flowers": ["roses"], "chocolates": ["dark"]},
                      "foodPrefs": {"allergies": ["dairy"], "diet": "veg"}})
    assert r == {"flowers": ["roses"], "chocolates": ["dark"], "allergies": ["dairy"], "diet": "veg"}
    assert recipient_of(None)["flowers"] == []


# ------------------------------------------------------------------ orders
@pytest.fixture
def world():
    s = InMemoryStore()
    s.add_user("arjun", gender="man", wants=["women"], age=27, moon_longitude=113.59)
    s.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46,
               foodPrefs={"diet": "veg", "allergies": ["nuts"]},
               littleThings={"flowers": ["sunflowers"], "chocolates": ["dark"]})
    s.add_user("kabir", gender="man", wants=["women"], age=28, moon_longitude=50.0)
    handle_swipe(s, "arjun", "meera", "like")
    handle_swipe(s, "meera", "arjun", "like")
    s.venues["test-cafe"] = CAFE
    s.shop = dict(BY_ID)
    date_id = handle_propose(s, "arjun", "arjun_meera", "test-cafe", ms(SAT_730), NOW)["dateId"]
    s.date_id = date_id
    return s


def order(world, uid="arjun"):
    return world.orders.get((uid, world.date_id))


def test_place_order_uses_catalogue_prices_and_stays_private(world):
    out = handle_place_order(world, "arjun", world.date_id,
                             [{"itemId": "sunflower-sunshine", "qty": 1}, {"itemId": "dark-70-duo", "qty": 2}],
                             "Can't wait to meet you 🌻", NOW)
    assert out == {"status": "placed", "total": 749 + 2 * 449}
    o = order(world)
    assert o["buyer"] == "arjun" and o["recipient"] == "meera" and o["status"] == "placed"
    assert o["deliverTo"]["name"] == "Test Cafe" and o["deliverAt"] == SAT_730
    assert [line["lineTotal"] for line in o["items"]] == [749, 898]
    assert ("meera", world.date_id) not in world.orders, "nothing is stored on Meera's side"
    assert all("Sunflower" not in m["text"] for m in world.messages["arjun_meera"]), "the chat never mentions it"


def test_replacing_and_cancelling(world):
    handle_place_order(world, "arjun", world.date_id, [{"itemId": "single-rose", "qty": 1}], None, NOW)
    handle_place_order(world, "arjun", world.date_id, [{"itemId": "gerbera-rainbow", "qty": 1}], None, NOW)
    assert [line["itemId"] for line in order(world)["items"]] == ["gerbera-rainbow"]
    assert handle_place_order(world, "arjun", world.date_id, [], None, NOW) == {"status": "cancelled", "total": 0}
    assert order(world)["status"] == "cancelled"


def test_unsafe_items_are_refused_by_the_server(world):
    with pytest.raises(MatchingError) as e:
        handle_place_order(world, "arjun", world.date_id, [{"itemId": "hazelnut-praline", "qty": 1}], None, NOW)
    assert e.value.code == "invalid-argument" and "Meera" in e.value.message
    with pytest.raises(MatchingError):
        handle_place_order(world, "arjun", world.date_id, [{"itemId": "caramel-brownie-bites", "qty": 1}], None, NOW)


@pytest.mark.parametrize("items,note,code", [
    ([{"itemId": "ghost", "qty": 1}], None, "not-found"),
    ([{"itemId": "single-rose", "qty": 0}], None, "invalid-argument"),
    ([{"itemId": "single-rose", "qty": 4}], None, "invalid-argument"),
    ([{"itemId": "single-rose", "qty": 1}, {"itemId": "single-rose", "qty": 1}], None, "invalid-argument"),
    ([{"itemId": i, "qty": 2} for i in ("single-rose", "gerbera-rainbow", "dark-70-duo", "milk-hearts")], None,
     "invalid-argument"),
    ([{"itemId": "single-rose", "qty": True}], None, "invalid-argument"),
    ([{"itemId": "single-rose", "qty": 1}], "x" * 121, "invalid-argument"),
    ("roses", None, "invalid-argument"),
])
def test_bad_orders(world, items, note, code):
    with pytest.raises(MatchingError) as e:
        handle_place_order(world, "arjun", world.date_id, items, note, NOW)
    assert e.value.code == code


def test_only_members_and_only_in_time(world):
    with pytest.raises(MatchingError) as e:
        handle_place_order(world, "kabir", world.date_id, [{"itemId": "single-rose", "qty": 1}], None, NOW)
    assert e.value.code == "not-found"
    late = SAT_730 - timedelta(hours=2)
    with pytest.raises(MatchingError) as e:
        handle_place_order(world, "arjun", world.date_id, [{"itemId": "single-rose", "qty": 1}], None, late)
    assert "3 hours" in e.value.message


def test_both_people_can_plan_their_own_surprise(world):
    handle_place_order(world, "arjun", world.date_id, [{"itemId": "sunflower-sunshine", "qty": 1}], None, NOW)
    handle_place_order(world, "meera", world.date_id, [{"itemId": "dark-truffles-9", "qty": 1}], None, NOW)
    assert order(world)["items"][0]["itemId"] == "sunflower-sunshine"
    assert order(world, "meera")["items"][0]["itemId"] == "dark-truffles-9"


def test_surprises_follow_the_date(world):
    handle_place_order(world, "arjun", world.date_id, [{"itemId": "single-rose", "qty": 1}], None, NOW)
    sun_1 = datetime(2026, 12, 6, 13, 0, tzinfo=IST)
    handle_respond(world, "meera", world.date_id, "counter", ms(sun_1), NOW)
    assert order(world)["deliverAt"] == sun_1, "moved with the date"
    handle_respond(world, "arjun", world.date_id, "cancel", None, NOW)
    assert order(world)["status"] == "cancelled", "cancelled with the date"
    with pytest.raises(MatchingError):
        handle_place_order(world, "arjun", world.date_id, [{"itemId": "single-rose", "qty": 1}], None, NOW)


def test_declined_date_cancels_surprise(world):
    handle_place_order(world, "arjun", world.date_id, [{"itemId": "single-rose", "qty": 1}], None, NOW)
    handle_respond(world, "meera", world.date_id, "decline", None, NOW)
    assert order(world)["status"] == "cancelled"


def test_paid_surprises_cant_be_changed(world):
    handle_place_order(world, "arjun", world.date_id, [{"itemId": "single-rose", "qty": 1}], None, NOW)
    world.orders[("arjun", world.date_id)]["payment"] = {"status": "paid", "amountPaise": 19900}
    with pytest.raises(MatchingError) as e:
        handle_place_order(world, "arjun", world.date_id, [{"itemId": "single-rose", "qty": 2}], None, NOW)
    assert "already paid" in e.value.message


def test_partner_backend_hears_about_cancelled_dates(monkeypatch):
    import partners_link

    calls = []
    monkeypatch.delenv("PARTNER_API_URL", raising=False)
    assert partners_link.notify_date_cancelled("d1", post=lambda u, s: calls.append(u)) is False, "off by default"
    monkeypatch.setenv("PARTNER_API_URL", "https://api.example/")
    monkeypatch.setenv("PARTNER_API_SECRET", "s3cret")
    assert partners_link.notify_date_cancelled("d1", post=lambda u, s: calls.append((u, s))) is True
    assert calls == [("https://api.example/internal/dates/d1/cancelled", "s3cret")]

    def boom(u, s):
        raise OSError("down")

    assert partners_link.notify_date_cancelled("d1", post=boom) is False, "never breaks the cancel"
