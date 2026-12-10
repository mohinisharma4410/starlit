import sys
from datetime import datetime, timezone
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.config import Settings  # noqa: E402
from app.db import Base, make_engine, make_sessionmaker  # noqa: E402
from app.main import create_app  # noqa: E402
from app.models import Partner, VenueListing  # noqa: E402
from app.services.bridge import RecordingBridge  # noqa: E402
from app.services.context import Ctx  # noqa: E402
from app.services.providers import FakeProvider  # noqa: E402

# Monday 7 Dec 2026, 10:00 IST
START = datetime(2026, 12, 7, 4, 30, tzinfo=timezone.utc)
SAT_730PM = datetime(2026, 12, 12, 14, 0, tzinfo=timezone.utc)   # Sat 12 Dec, 7:30 PM IST


class Clock:
    def __init__(self):
        self.now = START

    def __call__(self):
        return self.now


@pytest.fixture
def settings():
    return Settings(database_url="sqlite://", payments="fake", razorpay_webhook_secret="whsec_test",
                    admin_username="admin", admin_password="pw", secret_key="test-secret",
                    public_base_url="http://testserver")


@pytest.fixture
def world(settings):
    """Database + app + a café partner with one venue + a confirmed date in Firestore."""
    engine = make_engine(settings.database_url)
    Base.metadata.create_all(engine)
    sessions = make_sessionmaker(engine)
    bridge, clock = RecordingBridge(), Clock()
    app = create_app(settings, sessions=sessions, provider=FakeProvider(settings.public_base_url), bridge=bridge,
                     verify_token=lambda token: token, clock=clock)
    with sessions() as s:
        cafe = Partner(id="cafe", kind="venue", name="Bean & Bloom Ltd", status="active", commission_bps=1500)
        florist = Partner(id="florist", kind="florist", name="Petal Post", status="active", commission_bps=2000,
                          vendor_key="Petal Post (sample)")
        s.add_all([cafe, florist])
        s.add(VenueListing(id="bean-bloom", partner_id="cafe", name="Bean & Bloom", area="Malleshwaram",
                           opens="08:00", closes="22:00", closed_on=[], tables_per_slot=1, deposit_paise=50000))
        s.commit()
    bridge.dates["d1"] = {"pairId": "asha_karan", "users": ["asha", "karan"], "venueId": "bean-bloom",
                          "slot": SAT_730PM, "status": "accepted",
                          "people": {"asha": {"name": "Asha"}, "karan": {"name": "Karan"}}}

    class W:
        pass

    w = W()
    w.app, w.sessions, w.bridge, w.clock, w.settings = app, sessions, bridge, clock, settings
    w.client = TestClient(app)
    w.ctx = lambda: Ctx(s=sessions(), provider=app.state.provider, bridge=bridge, settings=settings, now=clock())
    return w


def auth(uid):
    return {"Authorization": f"Bearer {uid}"}
