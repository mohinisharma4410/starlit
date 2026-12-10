"""Sample flowers + chocolates catalogue.

    python tools/seed/seed_shop.py                       # (re)writes assets/data/shop_bengaluru.json
    python tools/seed/seed_shop.py --project starlit-dev  # also writes Firestore `shopItems`

Items and vendors are FICTIONAL (sample: true). Tags use the option ids from
lib/features/profile/domain/profile_options.dart (flowers / chocolates), so
picks can match a person's "little things". Real florists and chocolatiers
replace these in Phase 8.

Chocolate fields: contains [nuts|dairy|gluten|soy|egg], vegan (bool).
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "data" / "shop_bengaluru.json"

FLORIST = "Petal & Post (sample)"
CHOCOLATIER = "Cocoa Lane (sample)"

FLOWERS = [
    ("classic-red-roses", "Classic red roses (12)", ["roses"], 899, "A dozen long-stem red roses, hand-tied."),
    ("blush-pink-roses", "Blush pink roses (10)", ["roses"], 799, "Soft pink roses for a softer hello."),
    ("single-rose", "Single long-stem rose", ["roses"], 249, "One perfect rose. Sometimes that's enough."),
    ("sunflower-sunshine", "Sunflower sunshine bunch", ["sunflowers"], 749, "Five big sunflowers that light up a table."),
    ("sunflower-rose-mix", "Sunflowers & roses", ["sunflowers", "roses", "mixed"], 999, "Bright sunflowers with red roses."),
    ("white-lilies", "White lily bouquet", ["lilies"], 999, "Fragrant oriental lilies."),
    ("tulip-trio", "Tulip trio", ["tulips"], 1299, "Imported tulips in three colours."),
    ("purple-orchid", "Purple orchid stem", ["orchids"], 1199, "An elegant orchid in a glass vase."),
    ("orchid-lily-luxe", "Orchids & lilies", ["orchids", "lilies", "mixed"], 1799, "A statement bouquet."),
    ("gerbera-rainbow", "Gerbera rainbow", ["gerberas"], 599, "Ten cheerful gerberas in every colour."),
    ("mini-gerbera-jar", "Mini gerbera jar", ["gerberas"], 399, "A small jar of gerberas. Cute, not too much."),
    ("seasonal-mixed", "Seasonal mixed bouquet", ["mixed"], 849, "The florist's pick of the day."),
]

CHOCOLATES = [
    # id, name, tags, contains, vegan, price, description
    ("dark-70-duo", "70% dark bar duo", ["dark"], ["soy"], True, 449, "Two single-origin dark bars."),
    ("dark-orange-thins", "Dark orange thins", ["dark"], [], True, 499, "Crisp dark chocolate with orange zest."),
    ("vegan-almond-rocks", "Vegan dark almond rocks", ["dark"], ["nuts"], True, 549, "Roasted almonds in dark chocolate."),
    ("dark-truffles-9", "Dark truffle box (9)", ["truffles", "dark"], ["dairy"], False, 899, "Ganache truffles dusted in cocoa."),
    ("assorted-truffles-16", "Assorted truffles (16)", ["truffles", "milk", "dark", "white"], ["dairy", "soy", "gluten"],
     False, 1299, "A box of everything."),
    ("milk-hearts", "Milk chocolate hearts", ["milk"], ["dairy", "soy"], False, 399, "Smooth milk chocolate hearts."),
    ("gf-milk-minis", "Milk mini bars (gluten-free)", ["milk"], ["dairy"], False, 399, "Gluten-free mini bars."),
    ("white-raspberry", "White chocolate raspberry", ["white"], ["dairy"], False, 499, "White chocolate with freeze-dried raspberry."),
    ("hazelnut-praline", "Hazelnut praline box", ["hazelnut", "milk"], ["nuts", "dairy", "soy"], False, 699,
     "Crunchy hazelnut praline in milk chocolate."),
    ("sea-salt-caramel", "Sea salt caramel bites", ["caramel", "milk"], ["dairy", "soy"], False, 549, "Soft caramel centres."),
    ("caramel-brownie-bites", "Caramel brownie bites", ["caramel"], ["dairy", "gluten", "egg"], False, 599,
     "Fudgy brownies with a caramel swirl."),
    ("fruit-nut-slab", "Fruit & nut slab", ["fruit_nut", "milk"], ["nuts", "dairy", "soy"], False, 449,
     "Raisins and cashews in milk chocolate."),
]


def generate() -> list[dict]:
    items = []
    for i, name, tags, price, desc in FLOWERS:
        items.append({"id": i, "type": "flower", "name": name, "tags": tags, "price": price, "description": desc,
                      "vendor": FLORIST, "contains": [], "vegan": True, "city": "Bengaluru", "sample": True})
    for i, name, tags, contains, vegan, price, desc in CHOCOLATES:
        items.append({"id": i, "type": "chocolate", "name": name, "tags": tags, "price": price, "description": desc,
                      "vendor": CHOCOLATIER, "contains": contains, "vegan": vegan, "city": "Bengaluru", "sample": True})
    return items


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--project")
    ap.add_argument("--emulator")
    args = ap.parse_args()

    items = generate()
    OUT.write_text(json.dumps({"city": "Bengaluru", "sample": True, "items": items},
                              ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{len(items)} items -> {OUT.relative_to(ROOT)}")

    if args.project:
        if args.emulator:
            os.environ["FIRESTORE_EMULATOR_HOST"] = args.emulator
        import firebase_admin
        from firebase_admin import firestore

        firebase_admin.initialize_app(options={"projectId": args.project})
        db = firestore.client()
        batch = db.batch()
        for it in items:
            batch.set(db.document(f"shopItems/{it['id']}"), {k: v for k, v in it.items() if k != "id"})
        batch.commit()
        print(f"Wrote {len(items)} items to project {args.project}")


if __name__ == "__main__":
    main()
