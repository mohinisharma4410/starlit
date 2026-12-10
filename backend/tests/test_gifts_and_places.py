"""Paying for flowers & chocolates, and searching places for Day Out."""
import httpx
from conftest import auth

from app.models import LedgerEntry
from app.services import places


def order(w, status="placed"):
    w.bridge.orders[("karan", "d1")] = {"items": [
        {"itemId": "sunflower-sunshine", "name": "Sunflower sunshine", "price": 749, "qty": 1},
        {"itemId": "dark-truffles", "name": "Dark truffles", "price": 450, "qty": 2},
    ], "total": 1649, "status": status}
    w.bridge.vendors = {"sunflower-sunshine": "Petal Post (sample)", "dark-truffles": "Cocoa Co (sample)"}


def test_pay_for_a_surprise(world):
    order(world)
    r = world.client.post("/v1/gift-payments", json={"dateId": "d1"}, headers=auth("karan"))
    assert r.status_code == 200, r.text
    p = r.json()
    assert p["status"] == "pending" and p["amountPaise"] == 164900
    again = world.client.post("/v1/gift-payments", json={"dateId": "d1"}, headers=auth("karan")).json()
    assert again["payUrl"] == p["payUrl"], "same link, not a second charge"

    world.client.post(f"/fakepay/{p['payUrl'].rsplit('/', 1)[1]}", data={"action": "pay"})
    assert ("gift", "karan/d1", "paid") in world.bridge.writes
    with world.sessions() as s:
        e = s.query(LedgerEntry).one()
        assert (e.partner_id, e.gross_paise, e.commission_paise) == ("florist", 74900, 14980), \
            "only the partner florist's flowers; the chocolatier isn't a partner yet"
    assert world.client.post("/v1/gift-payments", json={"dateId": "d1"}, headers=auth("karan")).json()["status"] == "paid"


def test_nothing_to_pay_and_refunds(world):
    assert world.client.post("/v1/gift-payments", json={"dateId": "d1"}, headers=auth("asha")).status_code == 404
    order(world)
    p = world.client.post("/v1/gift-payments", json={"dateId": "d1"}, headers=auth("karan")).json()
    world.client.post(f"/fakepay/{p['payUrl'].rsplit('/', 1)[1]}", data={"action": "pay"})
    assert world.client.post("/v1/gift-payments/refund", json={"dateId": "d1"}, headers=auth("karan")).status_code == 409
    world.bridge.orders[("karan", "d1")]["status"] = "cancelled"
    out = world.client.post("/v1/gift-payments/refund", json={"dateId": "d1"}, headers=auth("karan")).json()
    assert out["refundedPaise"] == 164900


def test_places_search_needs_a_key(world):
    r = world.client.get("/v1/places/search?q=lalbagh", headers=auth("asha"))
    assert r.status_code == 503 and "isn't set up" in r.json()["message"]


def test_places_search_and_cache(world, settings):
    from dataclasses import replace

    calls = []

    def handler(request: httpx.Request):
        calls.append(request)
        assert request.headers["X-Goog-Api-Key"] == "k"
        assert "places.location" in request.headers["X-Goog-FieldMask"]
        return httpx.Response(200, json={"places": [{
            "id": "ChIJ1", "displayName": {"text": "Lalbagh Botanical Garden"}, "formattedAddress": "Mavalli, Bengaluru",
            "location": {"latitude": 12.9507, "longitude": 77.5848}, "rating": 4.6, "primaryType": "park",
            "googleMapsUri": "https://maps.google.com/?cid=1"}]})

    client = httpx.Client(transport=httpx.MockTransport(handler))
    ctx = world.ctx()
    ctx.settings = replace(settings, google_places_key="k")
    out = places.search(ctx, "lalbagh", 12.97, 77.59, client=client)
    assert out[0]["name"] == "Lalbagh Botanical Garden" and out[0]["lat"] == 12.9507
    ctx.commit()
    assert places.search(ctx, "  LALBAGH ", 12.971, 77.592, client=client) == out
    assert len(calls) == 1, "cached"
    ctx.s.close()


def test_florist_sees_what_to_deliver(world):
    from test_partner_portal import partner_client

    order(world)
    world.bridge.dates["d1"]["venue"] = {"name": "Bean & Bloom", "area": "Malleshwaram"}
    p = world.client.post("/v1/gift-payments", json={"dateId": "d1"}, headers=auth("karan")).json()
    world.client.post(f"/fakepay/{p['payUrl'].rsplit('/', 1)[1]}", data={"action": "pay"})

    florist = partner_client(world, "florist")
    home = florist.get("/partner").text
    assert "1 × Sunflower sunshine" in home and "Dark truffles" not in home, "only their own items"
    assert "Asha" in home and "Bean &amp; Bloom" in home and "Sat 12 Dec, 07:30 PM" in home
    with world.sessions() as s:
        from app.models import Payment

        pid = s.query(Payment).one().id
    florist.post(f"/partner/orders/{pid}/delivered")
    with world.sessions() as s:
        assert s.get(Payment, pid).fulfilment == {"Petal Post (sample)": "delivered"}
    assert "delivered" in florist.get("/partner").text
