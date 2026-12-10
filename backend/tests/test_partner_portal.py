"""The partner portal (magic link, decide, QR check-in) and the admin panel."""
import re
from datetime import timedelta

from conftest import SAT_730PM, auth
from fastapi.testclient import TestClient

from test_bookings import pay, reserve


def admin(w):
    return {"auth": ("admin", "pw")}


def partner_client(w, pid="cafe"):
    r = w.client.post(f"/admin/partners/{pid}/portal-link", **admin(w), follow_redirects=True)
    link = re.search(r"http://testserver(/partner/login/[\w-]+)", r.text).group(1)
    c = TestClient(w.app)
    assert c.get(link, follow_redirects=True).status_code == 200
    return c


def test_admin_needs_the_password(world):
    assert world.client.get("/admin").status_code == 401
    assert world.client.get("/admin", auth=("admin", "wrong")).status_code == 401
    assert "Overview" in world.client.get("/admin", **admin(world)).text


def test_onboard_a_partner_and_venue(world):
    r = world.client.post("/admin/partners", data={"kind": "venue", "name": "Little Napoli", "commission_pct": "12.5"},
                          **admin(world), follow_redirects=False)
    pid = r.headers["location"].rsplit("/", 1)[1]
    world.client.post(f"/admin/partners/{pid}", data={"status": "active", "commission_pct": "12.5"}, **admin(world))
    r = world.client.post(f"/admin/partners/{pid}/venues", data={
        "venue_id": "little-napoli", "name": "Little Napoli", "opens": "12:00", "closes": "23:00", "closed_on": "1",
        "tables_per_slot": "3", "deposit_rupees": "300", "auto_confirm": "on", "active": "on"}, **admin(world))
    assert r.status_code == 200
    assert ("venue", "little-napoli", True) in world.bridge.writes, "the app learns it's bookable"
    bad = world.client.post(f"/admin/partners/{pid}/venues", data={"venue_id": "x", "name": "X", "opens": "9am"},
                            **admin(world))
    assert bad.status_code == 400


def test_cross_site_form_posts_are_refused(world):
    r = world.client.post("/admin/expire-holds", **admin(world), headers={"Origin": "https://evil.example"})
    assert r.status_code == 403


def test_qr_check_in_counts_as_we_met(world):
    b = pay(world, reserve(world).json())
    token = b["qrUrl"].rsplit("/", 1)[1]
    venue = partner_client(world)

    world.clock.now = SAT_730PM - timedelta(hours=3)
    assert venue.post(f"/partner/checkin/{token}").status_code == 409, "too early"

    world.clock.now = SAT_730PM - timedelta(minutes=10)
    page = venue.get(f"/partner/checkin/{token}")
    assert "Asha &amp; Karan" in page.text and "Check them in" in page.text
    done = venue.post(f"/partner/checkin/{token}")
    assert "Checked in" in done.text
    assert ("checked_in", b["id"], "d1") in world.bridge.writes, "first date confirmed in Firestore"
    assert world.client.get(f"/v1/bookings/{b['id']}", headers=auth("asha")).json()["status"] == "checked_in"


def test_other_venues_cant_check_in(world):
    b = pay(world, reserve(world).json())
    token = b["qrUrl"].rsplit("/", 1)[1]
    florist = partner_client(world, "florist")
    assert florist.get(f"/partner/checkin/{token}").status_code == 404
    stranger = TestClient(world.app)
    assert stranger.get(f"/partner/checkin/{token}").status_code == 401


def test_venue_confirms_or_declines(world):
    from app.models import VenueListing

    with world.sessions() as s:
        s.get(VenueListing, "bean-bloom").auto_confirm = False
        s.commit()
    b = pay(world, reserve(world).json())
    venue = partner_client(world)
    home = venue.get("/partner")
    assert "Asha &amp; Karan" in home.text and "Confirm" in home.text
    venue.post(f"/partner/bookings/{b['id']}/decline")
    after = world.client.get(f"/v1/bookings/{b['id']}", headers=auth("asha")).json()
    assert after["status"] == "declined" and after["refundPaise"] == 50000


def test_blackout_closes_slots(world):
    venue = partner_client(world)
    r = venue.post("/partner/blackouts", data={"venue_id": "bean-bloom", "day": "2026-12-12", "start": "18:00",
                                               "end": "23:00", "reason": "Private party"})
    assert r.status_code == 200
    slots = world.client.get("/v1/venues/bean-bloom/availability?date=2026-12-12", headers=auth("asha")).json()
    assert all(not s["at"].startswith("2026-12-12T14:00") for s in slots["slots"])
    assert reserve(world).status_code == 409


def test_trust_and_safety_queues(world):
    from datetime import datetime, timezone

    world.bridge.verifications = [{"uid": "asha", "name": "Asha", "pose": "Give a thumbs up 👍", "submittedAt": None,
                                   "selfieUrl": "https://signed/selfie", "photos": ["https://p/1"]}]
    world.bridge.reports = [{"id": "r1", "target": "dev", "targetName": "Dev", "reporter": "meera", "reporterName": "Meera",
                             "reason": "scam", "details": "asked for money", "context": {"screen": "chat"},
                             "priority": "normal", "createdAt": datetime(2026, 12, 7, tzinfo=timezone.utc)}]
    page = world.client.get("/admin/safety", **admin(world)).text
    assert "Give a thumbs up" in page and "https://signed/selfie" in page and "asked for money" in page

    world.client.post("/admin/safety/verifications/asha", data={"decision": "approve"}, **admin(world))
    world.client.post("/admin/safety/reports/r1", data={"action": "suspend", "note": "3rd report"}, **admin(world))
    assert ("verification", "asha", True, "") in world.bridge.writes
    assert ("report", "r1", "suspend") in world.bridge.writes
    assert world.client.post("/admin/safety/reports/r1", data={"action": "ban-forever"}, **admin(world)).status_code == 400
    assert world.client.get("/admin/safety").status_code == 401


def test_beta_page_feedback_errors_and_version_gate(world):
    from datetime import datetime, timezone

    at = datetime(2026, 12, 9, tzinfo=timezone.utc)
    world.bridge.feedback = [
        {"id": "f1", "uid": "asha", "name": "Asha", "kind": "bug", "text": "Map didn't load", "appBuild": 10,
         "platform": "android", "status": "new", "createdAt": at},
        {"id": "f2", "uid": "karan", "name": "Karan", "kind": "love", "text": "Ring animation!", "appBuild": 10,
         "platform": "ios", "status": "new", "createdAt": at},
    ]
    world.bridge.errors = [{"id": "e1", "message": "Null check operator", "stack": "#0 main", "count": 7, "fatal": True,
                            "builds": [10], "platforms": ["android"], "lastAt": at, "status": "open"}]
    page = world.client.get("/admin/beta", **admin(world)).text
    assert "Map didn" in page and "Ring animation!" in page and "Null check operator" in page
    bugs = world.client.get("/admin/beta?kind=bug", **admin(world)).text
    assert "Map didn" in bugs and "Ring animation!" not in bugs

    world.client.post("/admin/beta/feedback/f1", data={"status": "planned"}, **admin(world))
    world.client.post("/admin/beta/errors/e1", data={"status": "fixed"}, **admin(world))
    assert ("feedback", "f1", "planned") in world.bridge.writes and ("error", "e1", "fixed") in world.bridge.writes

    ok = world.client.post("/admin/beta/app-config", data={"min_build": 9, "latest_build": 11, "message": "Faster feed",
                                                            "android_url": "https://play.google.com/x"}, **admin(world))
    assert ok.status_code in (200, 303)
    assert world.bridge.app_config["minBuild"] == 9 and world.bridge.app_config["latestBuild"] == 11
    bad = world.client.post("/admin/beta/app-config", data={"min_build": 12, "latest_build": 11}, **admin(world))
    assert bad.status_code == 400
    assert world.client.post("/admin/beta/feedback/f1", data={"status": "lol"}, **admin(world)).status_code == 400
