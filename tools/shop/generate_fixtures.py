"""Shared test vectors for the Dart gift picks.

    python tools/shop/generate_fixtures.py
writes test/fixtures/shop_vectors.json (used by test/shop/shop_test.dart)
"""
from __future__ import annotations

import json
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))
sys.path.insert(0, str(ROOT / "tools" / "seed"))

from seed_users import OPTIONS  # noqa: E402
from shop import pick_gifts  # noqa: E402

ITEMS = json.loads((ROOT / "assets/data/shop_bengaluru.json").read_text(encoding="utf-8"))["items"]


def main():
    rng = random.Random(5)
    cases = []
    for i in range(80):
        r = {
            "flowers": ["none"] if i % 9 == 0 else rng.sample(OPTIONS["flowers"][:-1], rng.randint(0, 2)),
            "chocolates": ["none"] if i % 11 == 0 else rng.sample(OPTIONS["chocolates"][:-1], rng.randint(0, 2)),
            "allergies": rng.sample(OPTIONS["allergies"], rng.randint(0, 2)) if rng.random() < 0.4 else [],
            "diet": rng.choice(OPTIONS["diets"] + [None]),
        }
        cases.append({"recipient": r, "expected": pick_gifts(ITEMS, r)})
    out = ROOT / "test" / "fixtures" / "shop_vectors.json"
    out.write_text(json.dumps({"cases": cases}, indent=1, ensure_ascii=False), encoding="utf-8")
    print(f"wrote {len(cases)} cases -> {out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
