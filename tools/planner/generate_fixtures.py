"""Shared test vectors for the Dart planner (venue scoring, slots, formatting).

    python tools/planner/generate_fixtures.py
writes test/fixtures/planner_vectors.json (used by test/planner/planner_test.dart)
"""
from __future__ import annotations

import json
import random
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))
sys.path.insert(0, str(ROOT / "tools" / "seed"))

from planner import format_slot, rank_venues, slots_for_day  # noqa: E402
from seed_users import OPTIONS  # noqa: E402

VENUES = json.loads((ROOT / "assets/data/venues_bengaluru.json").read_text(encoding="utf-8"))["venues"]
IST = ZoneInfo("Asia/Kolkata")


def random_person(rng):
    return {
        "diet": rng.choice(OPTIONS["diets"]),
        "cuisines": rng.sample(OPTIONS["cuisines"], rng.randint(1, 4)),
        "allergies": rng.sample(OPTIONS["allergies"], 1) if rng.random() < 0.2 else [],
        "budget": rng.choice(OPTIONS["budgets"] + [None]),
        "vibes": rng.sample(OPTIONS["vibes"], rng.randint(0, 3)),
        "lat": round(12.97 + rng.uniform(-0.08, 0.08), 4),
        "lon": round(77.61 + rng.uniform(-0.08, 0.08), 4),
    }


def main():
    rng = random.Random(11)
    scoring = []
    for _ in range(80):
        a, b = random_person(rng), random_person(rng)
        ranked = rank_venues(VENUES, a, b)
        scoring.append({
            "a": a, "b": b,
            "ranked": [{"id": v["id"], "fit": s["fit"], "distanceKm": s["distanceKm"]} for v, s in ranked],
        })

    slots = []
    for _ in range(40):
        v = rng.choice(VENUES)
        now = datetime(2026, 12, 4, tzinfo=IST) + timedelta(minutes=rng.randrange(0, 7 * 24 * 60, 5))
        day = (now + timedelta(days=rng.randint(0, 3))).astimezone(IST).date()
        out = slots_for_day(v, day, now)
        slots.append({
            "venueId": v["id"], "nowMs": int(now.timestamp() * 1000), "day": day.isoformat(),
            "slotsMs": [int(s.timestamp() * 1000) for s in out],
        })

    formats = []
    for _ in range(20):
        t = datetime(2026, 1, 1, tzinfo=timezone.utc) + timedelta(minutes=30 * rng.randrange(0, 2 * 365 * 48))
        formats.append({"ms": int(t.timestamp() * 1000), "text": format_slot(t)})

    out = ROOT / "test" / "fixtures" / "planner_vectors.json"
    out.write_text(json.dumps({"scoring": scoring, "slots": slots, "formats": formats}, indent=1, ensure_ascii=False), encoding="utf-8")
    print(f"wrote {len(scoring)} scoring + {len(slots)} slot + {len(formats)} format cases -> {out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
