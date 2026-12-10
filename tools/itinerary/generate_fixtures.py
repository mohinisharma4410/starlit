"""Shared test vectors for the Dart Day Out engine.

    python tools/itinerary/generate_fixtures.py
writes test/fixtures/itinerary_vectors.json (used by test/itinerary/itinerary_engine_test.dart)
"""
from __future__ import annotations

import json
import random
import sys
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))
sys.path.insert(0, str(ROOT / "tools" / "seed"))

from itinerary.engine import BUDGETS, MOODS, generate, schedule, travel_minutes, validate_inputs  # noqa: E402
from seed_users import OPTIONS  # noqa: E402

VENUES = json.loads((ROOT / "assets/data/venues_bengaluru.json").read_text(encoding="utf-8"))["venues"]
ACTIVITIES = json.loads((ROOT / "assets/data/activities_bengaluru.json").read_text(encoding="utf-8"))["activities"]
NOW = datetime(2026, 12, 7, 10, 0, tzinfo=ZoneInfo("Asia/Kolkata"))
HOURS = [("07:00", "11:00"), ("09:00", "14:00"), ("10:00", "18:00"), ("11:00", "21:00"),
         ("13:00", "20:00"), ("16:00", "23:00"), ("10:00", "23:30")]
DATES = ["2026-12-12", "2026-12-13", "2026-12-14", "2026-12-16"]


def person(rng: random.Random) -> dict:
    lat, lon = (12.97, 77.59) if rng.random() < 0.2 else (round(rng.uniform(12.90, 13.04), 4),
                                                          round(rng.uniform(77.55, 77.75), 4))
    return {
        "diet": rng.choice(OPTIONS["diets"]),
        "cuisines": rng.sample(OPTIONS["cuisines"], rng.randint(1, 4)),
        "allergies": rng.sample(OPTIONS["allergies"], 1) if rng.random() < 0.15 else [],
        "budget": rng.choice(OPTIONS["budgets"]),
        "vibes": rng.sample(OPTIONS["vibes"], rng.randint(1, 3)),
        "hobbies": rng.sample(OPTIONS["hobbies"], rng.randint(1, 5)),
        "lat": None if rng.random() < 0.1 else lat,
        "lon": None if rng.random() < 0.1 else lon,
    }


def main():
    rng = random.Random(7)
    cases = []
    for i in range(60):
        start, end = HOURS[i % len(HOURS)]
        inputs = {"date": DATES[i % len(DATES)], "start": start, "end": end,
                  "mood": MOODS[i % len(MOODS)], "budget": list(BUDGETS)[i % len(BUDGETS)]}
        a, b = person(rng), person(rng)
        stops = generate(inputs, a, b, VENUES, ACTIVITIES)
        times = schedule(stops, int(start[:2]) * 60 + int(start[3:]))
        cases.append({
            "inputs": inputs, "a": a, "b": b,
            "stops": [{"refId": s["refId"], "kind": s["kind"], "meal": s["meal"], "notBefore": s["notBefore"]}
                      for s in stops],
            "times": [[t["travel"], t["start"], t["end"]] for t in times],
        })

    places = VENUES + ACTIVITIES
    travel = []
    for _ in range(40):
        p, q = rng.sample(places, 2)
        travel.append({"from": p["id"], "to": q["id"], "minutes": travel_minutes(p, q)})

    checks = []
    for inp in [
        {"date": "2026-12-12", "start": "11:00", "end": "21:00", "mood": "chill", "budget": "comfy"},
        {"date": "2026-12-06", "start": "11:00", "end": "21:00", "mood": "chill", "budget": "comfy"},
        {"date": "2026-12-21", "start": "11:00", "end": "21:00", "mood": "chill", "budget": "comfy"},
        {"date": "2026-12-12", "start": "06:30", "end": "12:00", "mood": "chill", "budget": "comfy"},
        {"date": "2026-12-12", "start": "11:00", "end": "13:30", "mood": "chill", "budget": "comfy"},
        {"date": "2026-12-12", "start": "08:00", "end": "23:00", "mood": "chill", "budget": "comfy"},
        {"date": "2026-12-12", "start": "11:00", "end": "21:00", "mood": "sleepy", "budget": "comfy"},
        {"date": "2026-12-12", "start": "11:00", "end": "21:00", "mood": "artsy", "budget": "free"},
        {"date": "2026-12-07", "start": "10:30", "end": "18:00", "mood": "artsy", "budget": "easy"},
        {"date": "2026-12-07", "start": "11:00", "end": "18:00", "mood": "artsy", "budget": "easy"},
    ]:
        checks.append({"inputs": inp, "error": validate_inputs(inp, NOW)})

    out = ROOT / "test" / "fixtures" / "itinerary_vectors.json"
    out.write_text(json.dumps({"now": NOW.isoformat(), "cases": cases, "travel": travel, "checks": checks},
                              indent=1, ensure_ascii=False), encoding="utf-8")
    print(f"wrote {len(cases)} days, {len(travel)} trips, {len(checks)} input checks -> {out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
