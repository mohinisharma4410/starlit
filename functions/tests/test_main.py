"""Tests for the calc_kundli Cloud Function logic (no Firebase needed)."""
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from firebase_functions import https_fn  # noqa: E402

import main  # noqa: E402


class FakeDoc:
    def __init__(self, store, path):
        self.store, self.path = store, path

    def set(self, data, merge=False):
        self.store[self.path] = {**self.store.get(self.path, {}), **data} if merge else data


class FakeDb:
    def __init__(self):
        self.store = {}

    def document(self, path):
        return FakeDoc(self.store, path)


BIRTH = {"year": 1995, "month": 3, "day": 14, "hour": 10, "minute": 30,
         "tz": "Asia/Kolkata", "lat": 28.6139, "lon": 77.2090}


def test_writes_only_derived_values_to_private_doc():
    db = FakeDb()
    out = main.handle_calc_kundli("u1", dict(BIRTH), db)
    assert out == {"ok": True, "birthTimeApprox": False}
    doc = db.store["users/u1/private/kundli"]
    assert doc["rashi"] == 3 and doc["nakshatra"] == 8  # Karka, Ashlesha
    for raw in ("year", "month", "day", "hour", "minute", "lat", "lon"):
        assert raw not in doc


def test_writes_stars_summary_and_marks_profile_ready():
    db = FakeDb()
    db.store["users/u1"] = {"name": "Asha"}
    main.handle_calc_kundli("u1", dict(BIRTH), db)
    assert db.store["users/u1/private/stars"]["moonSign"] == "Cancer"
    assert db.store["users/u1/private/stars"]["nakshatra"] == "Ashlesha"
    assert db.store["users/u1"] == {"name": "Asha", "kundliReady": True}  # merged, nothing else touched


def test_unknown_birth_time():
    db = FakeDb()
    data = {**BIRTH, "hour": None, "minute": None}
    assert main.handle_calc_kundli("u2", data, db)["birthTimeApprox"] is True


@pytest.mark.parametrize("patch", [{"month": 13}, {"lat": 120}, {"tz": "Mars/Olympus"},
                                   {"day": 31, "month": 2}, {"year": "1995"}, {"hour": 25}])
def test_rejects_bad_input(patch):
    with pytest.raises(https_fn.HttpsError):
        main.handle_calc_kundli("u3", {**BIRTH, **patch}, FakeDb())
