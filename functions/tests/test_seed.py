"""The seed script must produce valid users that match the app's option ids."""
import re
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "seed"))

import seed_users  # noqa: E402

DART_OPTIONS = (ROOT / "lib/features/profile/domain/profile_options.dart").read_text(encoding="utf-8")


def dart_ids(list_name: str) -> list[str]:
    block = re.search(rf"static const {list_name} = \[(.*?)\];", DART_OPTIONS, re.S).group(1)
    return re.findall(r"ChoiceOption\('([^']+)'", block)


def test_option_ids_match_the_app():
    for key in seed_users.OPTIONS:
        assert seed_users.OPTIONS[key] == dart_ids(key), key


def test_generated_users_are_valid_and_deterministic():
    today = date(2026, 12, 4)
    users = seed_users.generate(60, seed=1, city_key="pune", today=today)
    assert users == seed_users.generate(60, seed=1, city_key="pune", today=today)
    for u in users:
        p, b = u["profile"], u["birth"]
        had_birthday = (b["month"], b["day"]) <= (today.month, today.day)
        assert p["age"] == today.year - b["year"] - (0 if had_birthday else 1)
        assert 21 <= p["age"] <= 36 and p["ageMin"] >= 18 and p["ageMin"] <= p["age"] <= p["ageMax"]
        assert p["onboardingComplete"] and p["kundliReady"] and p["seeded"]
        assert b["timeUnknown"] == (b["hour"] is None)
        assert set(u["kundli"]) >= {"rashi", "nakshatra", "pada", "moonDegreeInSign"}
        assert p["foodPrefs"]["cuisines"] and p["datePrefs"]["vibes"] and p["littleThings"]["hobbies"]


def test_preview_feeds_are_not_empty():
    users = seed_users.generate(120, seed=3, city_key="bengaluru", today=date(2026, 12, 4))
    stats = seed_users.preview_stats(users)
    assert stats["feedSizeAvg"] > 5
    assert stats["usersWithEmptyFeed"] < 10
