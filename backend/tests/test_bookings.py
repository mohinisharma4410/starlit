"""Reserve a table for a date, pay the deposit, check in at the venue."""
import json
from datetime import timedelta

from conftest import SAT_730PM, auth

from app.models import Booking, LedgerEntry, Payment
from app.services import ledger
from app.services.providers import sign


def reserve(w, uid="asha", date_id="d1"):
    return w.client.post("/v1/bookings", json={"dateId": date_id}, headers=auth(uid))


def pay(w, booking):
    """Open the (fake) payment link and pay, like the guest would."""
    link_id = booking["payUrl"].rsplit("/", 1)[1]
    r = w.client.post(f"/fakepay/{link_id}", data={"action": "pay"})
    assert r.status_code == 200 and "Payment received" in r.text
    return w.client.get(f"/v1/bookings/{booking['id']}", headers=auth("asha")).json()


def test_needs_sign_in(world):
    assert world.client.post("/v1/bookings", json={"dateId": "d1"}).status_code == 401


def test_reserve_pay_and_confirm(world):
    r = reserve(world)
    assert r.status_code == 200, r.text
    b = r.json()
    assert b["status"] == "held" and b["depositPaise"] == 50000 and b["payUrl"].startswith("http://testserver/fakepay/")
    assert ("booking", b["id"], "held") in world.bridge.writes, "Firestore told straight away"
    assert reserve(world, "karan").json()["id"] == b["id"], "both people see the same booking"

    b = pay(world, b)
    assert b["status"] == "confirmed"
    assert b["qrUrl"].startswith("http://testserver/partner/checkin/")
    assert "payUrl" not in b
    assert ("booking", b["id"], "confirmed") in world.bridge.writes

    with world.sessions() as s:
        e = s.query(LedgerEntry).one()
        assert (e.partner_id, e.gross_paise, e.commission_paise, e.net_paise) == ("cafe", 50000, 7500, 42500)


def test_the_table_is_taken_once(world):
    world.bridge.dates["d2"] = {**world.bridge.dates["d1"], "pairId": "meera_rohan", "users": ["meera", "rohan"]}
    assert reserve(world).status_code == 200
    r = reserve(world, "meera", "d2")
    assert r.status_code == 409 and "fully booked" in r.json()["message"]

    # The first hold lapses unpaid: the table frees up.
    world.clock.now += timedelta(minutes=21)
    assert reserve(world, "meera", "d2").status_code == 200


def test_only_people_on_the_date_and_only_confirmed_dates(world):
    assert reserve(world, "kabir").status_code == 404
    world.bridge.dates["d1"]["status"] = "proposed"
    assert reserve(world).status_code == 409


def test_not_a_partner_venue(world):
    world.bridge.dates["d1"]["venueId"] = "some-other-cafe"
    r = reserve(world)
    assert r.status_code == 409 and "doesn't take bookings" in r.json()["message"]


def test_cancel_refunds_by_how_early(world):
    b = pay(world, reserve(world).json())
    r = world.client.post(f"/v1/bookings/{b['id']}/cancel", headers=auth("karan"))
    assert r.json()["status"] == "cancelled" and r.json()["refundPaise"] == 50000, "5 days ahead: all of it"
    with world.sessions() as s:
        assert sum(e.net_paise for e in s.query(LedgerEntry)) == 0, "refund reverses the venue's share"


def test_late_cancel_gets_half_then_nothing(world):
    b = pay(world, reserve(world).json())
    world.clock.now = SAT_730PM - timedelta(hours=5)
    assert world.client.post(f"/v1/bookings/{b['id']}/cancel", headers=auth("asha")).json()["refundPaise"] == 25000

    world.bridge.dates["d3"] = {**world.bridge.dates["d1"], "slot": SAT_730PM + timedelta(minutes=30)}
    b3 = pay(world, reserve(world, "asha", "d3").json())
    world.clock.now = SAT_730PM + timedelta(minutes=0)
    assert world.client.post(f"/v1/bookings/{b3['id']}/cancel", headers=auth("asha")).json()["refundPaise"] == 0


def test_venue_that_confirms_itself(world):
    with world.sessions() as s:
        s.get(__import__("app.models", fromlist=["VenueListing"]).VenueListing, "bean-bloom").auto_confirm = False
        s.commit()
    b = pay(world, reserve(world).json())
    assert b["status"] == "requested" and b["venueConfirms"]


def paid_webhook(w, booking_id, event_id="evt_late"):
    with w.sessions() as s:
        p = s.query(Payment).filter_by(booking_id=booking_id).one()
        body = json.dumps({"event": "payment_link.paid", "payload": {
            "payment_link": {"entity": {"id": p.provider_link_id, "amount_paid": p.amount_paise}},
            "payment": {"entity": {"id": "pay_late", "amount": p.amount_paise}}}}).encode()
    return w.client.post("/webhooks/razorpay", content=body,
                         headers={"X-Razorpay-Signature": sign(body, "whsec_test"), "X-Razorpay-Event-Id": event_id})


def test_paying_just_as_the_hold_ran_out(world):
    """Paid at the last second, but the webhook arrives after the hold lapsed."""
    b = reserve(world).json()
    world.clock.now += timedelta(minutes=25)
    world.client.post("/admin/expire-holds", auth=("admin", "pw"))
    paid_webhook(world, b["id"])
    assert world.client.get(f"/v1/bookings/{b['id']}", headers=auth("asha")).json()["status"] == "confirmed", \
        "the table was still free, so it's theirs"


def test_paying_after_someone_else_took_the_table(world):
    b = reserve(world).json()
    world.clock.now += timedelta(minutes=25)
    world.client.post("/admin/expire-holds", auth=("admin", "pw"))
    world.bridge.dates["d2"] = {**world.bridge.dates["d1"], "pairId": "meera_rohan", "users": ["meera", "rohan"]}
    pay(world, reserve(world, "meera", "d2").json())
    paid_webhook(world, b["id"])
    late = world.client.get(f"/v1/bookings/{b['id']}", headers=auth("asha")).json()
    assert late["status"] == "expired" and late["refundPaise"] == 50000, "money goes straight back"


def test_webhook_signature_and_retries(world):
    b = reserve(world).json()
    with world.sessions() as s:
        p = s.query(Payment).one()
        body = json.dumps({"event": "payment_link.paid", "payload": {
            "payment_link": {"entity": {"id": p.provider_link_id, "amount_paid": 50000}},
            "payment": {"entity": {"id": "pay_123", "amount": 50000}}}}).encode()
    bad = world.client.post("/webhooks/razorpay", content=body, headers={"X-Razorpay-Signature": "nope"})
    assert bad.status_code == 400
    headers = {"X-Razorpay-Signature": sign(body, "whsec_test"), "X-Razorpay-Event-Id": "evt_1"}
    assert world.client.post("/webhooks/razorpay", content=body, headers=headers).json()["result"] == "paid"
    assert world.client.post("/webhooks/razorpay", content=body, headers=headers).json()["result"] == "duplicate"
    with world.sessions() as s:
        assert s.query(LedgerEntry).count() == 1, "applied once"
        assert s.get(Booking, b["id"]).status == "confirmed"


def test_underpaid_link_is_not_accepted(world):
    reserve(world)
    with world.sessions() as s:
        p = s.query(Payment).one()
        body = json.dumps({"event": "payment_link.paid", "payload": {
            "payment_link": {"entity": {"id": p.provider_link_id, "amount_paid": 100}},
            "payment": {"entity": {"id": "pay_x", "amount": 100}}}}).encode()
    r = world.client.post("/webhooks/razorpay", content=body,
                          headers={"X-Razorpay-Signature": sign(body, "whsec_test"), "X-Razorpay-Event-Id": "e2"})
    assert r.json()["result"] == "underpaid"


def test_payouts(world):
    pay(world, reserve(world).json())
    ctx = world.ctx()
    payout = ledger.create_payout(ctx, "cafe")
    assert payout.amount_paise == 42500
    ctx.commit()
    assert ledger.balance(ctx, "cafe")["unpaidPaise"] == 0
    ledger.mark_paid(ctx, payout.id, "UTR123")
    ctx.commit()
    ctx.s.close()


def test_cancelled_date_releases_the_table_and_refunds(world, settings):
    from dataclasses import replace

    world.app.state.settings = replace(settings, internal_secret="s3cret")
    b = pay(world, reserve(world).json())
    url = "/internal/dates/d1/cancelled"
    assert world.client.post(url).status_code == 403
    assert world.client.post(url, headers={"X-Internal-Secret": "wrong"}).status_code == 403
    r = world.client.post(url, headers={"X-Internal-Secret": "s3cret"})
    assert r.json() == {"ok": True, "bookings": 1, "gifts": 0}
    after = world.client.get(f"/v1/bookings/{b['id']}", headers=auth("asha")).json()
    assert after["status"] == "cancelled" and after["refundPaise"] == 50000
