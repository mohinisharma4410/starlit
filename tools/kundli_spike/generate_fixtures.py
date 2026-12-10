"""Generate shared test vectors so the Dart port is tested against the Python reference.

    python tools/kundli_spike/generate_fixtures.py
writes test/fixtures/ashtakoota_vectors.json (consumed by test/kundli/ashtakoota_test.dart)
"""
from __future__ import annotations

import json
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))

from kundli_engine import MoonProfile, match, to_vibe  # noqa: E402


def profile_dict(p: MoonProfile) -> dict:
    return {"rashi": p.rashi, "nakshatra": p.nakshatra, "pada": p.pada, "degreeInSign": round(p.degree_in_sign, 6)}


def main() -> None:
    rng = random.Random(7)
    longitudes = [rng.uniform(0, 360) for _ in range(300)]
    # Edge cases: Dhanu / Makara half-sign split and sign/nakshatra boundaries.
    longitudes += [254.99, 255.01, 284.99, 285.01, 0.0, 29.999, 30.0, 359.999, 13.3333, 13.3334]
    profiles = [MoonProfile.from_longitude(x) for x in longitudes]

    genders = ["man", "woman", "nonbinary"]
    cases = []
    for i in range(800):
        a, b = rng.choice(profiles), rng.choice(profiles)
        ga, gb = (["man", "woman"] if i % 4 == 0 else ["woman", "man"] if i % 4 == 1
                  else [rng.choice(genders), rng.choice(genders)])
        res = match(a, b, ga, gb)
        v = to_vibe(res)
        cases.append({
            "a": profile_dict(a), "b": profile_dict(b), "aGender": ga, "bGender": gb,
            "kootas": {k.key: k.score for k in res.kootas}, "total": res.total,
            "percent": v["percent"], "tag": v["tag"], "highlights": v["highlights"],
        })

    from_longitude = [{"longitude": x, **profile_dict(MoonProfile.from_longitude(x))} for x in longitudes]
    out = ROOT / "test" / "fixtures" / "ashtakoota_vectors.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({"fromLongitude": from_longitude, "cases": cases}, indent=1, ensure_ascii=False), encoding="utf-8")
    print(f"wrote {len(cases)} cases + {len(from_longitude)} longitude vectors -> {out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
