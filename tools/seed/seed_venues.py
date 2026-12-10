"""Sample venues for the launch city (Bengaluru).

    python tools/seed/seed_venues.py                      # (re)writes assets/data/venues_bengaluru.json
    python tools/seed/seed_venues.py --project starlit-dev # also writes them to Firestore `venues`
    python tools/seed/seed_venues.py --emulator localhost:8080 --project demo-starlit

The names are FICTIONAL (sample: true) and are placed in real neighbourhoods
with realistic hours, prices and menus. Replace with real partner venues in
Phase 8. Option ids match lib/features/profile/domain/profile_options.dart.
"""
from __future__ import annotations

import argparse
import json
import os
import random
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "data" / "venues_bengaluru.json"

AREAS = {  # approximate neighbourhood centres
    "Indiranagar": (12.9719, 77.6412), "Koramangala": (12.9352, 77.6245), "HSR Layout": (12.9116, 77.6474),
    "Jayanagar": (12.9308, 77.5838), "Whitefield": (12.9698, 77.7500), "Malleshwaram": (13.0031, 77.5643),
    "MG Road": (12.9756, 77.6066), "Church Street": (12.9748, 77.6050), "JP Nagar": (12.9063, 77.5857),
    "Frazer Town": (12.9988, 77.6132), "Hebbal": (13.0358, 77.5970), "Basavanagudi": (12.9422, 77.5737),
    "BTM Layout": (12.9166, 77.6101), "Sadashivanagar": (13.0068, 77.5813),
}
ROADS = ["100 Feet Road", "80 Feet Road", "1st Main", "4th Cross", "12th Main", "Residency Road", "CMH Road",
         "Sampige Road", "DVG Road", "Outer Ring Road"]

# category: names, cuisines, vibes, dietOptions, price bands, hours, allergy-friendly pool, highlights, blurb
CATEGORIES = {
    "cafe": dict(
        names=["Bean & Bloom", "The Little Crumb", "Morning Ritual Cafe", "Filter & Foam", "Paper Lantern Cafe",
               "Brew Theory", "Crumbs & Co."],
        cuisines=[["cafe_bakery"], ["cafe_bakery", "continental"]], vibes=[["cosy"], ["cosy", "quiet"]],
        diets=[["veg", "egg", "nonveg"], ["veg", "egg", "nonveg", "vegan"]], prices=["lt1000", "1000_2500"],
        hours=("08:00", "22:00"), allergy=["gluten", "nuts", "dairy"],
        highlights=["Pour-over coffee", "Almond croissant", "Avocado toast", "Filter coffee tiramisu", "Shakshuka"],
        blurb="Sunlit corners, good coffee and pastries worth sharing."),
    "rooftop": dict(
        names=["Skyline Social", "Cloud Nine Terrace", "The High Deck", "Starlight Rooftop", "Altitude 21"],
        cuisines=[["continental", "north_indian"], ["continental", "chinese"]], vibes=[["rooftop"], ["rooftop", "live_music"]],
        diets=[["veg", "egg", "nonveg"]], prices=["2500_5000"], hours=("12:00", "23:30"), allergy=["nuts", "seafood"],
        highlights=["Sunset mocktails", "Paneer tikka sliders", "Wood-fired pizza", "Live acoustic Fridays"],
        blurb="City lights, a breeze and a long table for two."),
    "south_indian": dict(
        names=["Annapoorna Tiffins", "Benne Dosa Mane", "Banana Leaf House", "Udupi Ruchi", "Tiffin Tales"],
        cuisines=[["south_indian"]], vibes=[["quiet"], ["quiet", "outdoorsy"]],
        diets=[["veg", "jain"], ["veg"]], prices=["lt1000"], hours=("07:00", "22:00"), allergy=["egg", "seafood", "nuts"],
        highlights=["Benne masala dosa", "Ghee pongal", "Filter coffee", "Kesari bath", "Rava idli"],
        blurb="Pure veg classics, served hot and fast."),
    "italian": dict(
        names=["Trattoria Luna", "Basil & Burrata", "Little Napoli", "Olive Lane", "Pasta Street"],
        cuisines=[["italian"], ["italian", "continental"]], vibes=[["cosy"], ["cosy", "fine_dining"]],
        diets=[["veg", "egg", "nonveg", "vegan"]], prices=["1000_2500", "2500_5000"], hours=("12:00", "23:00"),
        allergy=["nuts", "seafood", "soy"],
        highlights=["Handmade pappardelle", "Burrata with heirloom tomatoes", "Tiramisu", "Neapolitan margherita"],
        blurb="Candlelight, fresh pasta and an unhurried evening."),
    "asian": dict(
        names=["Lotus Lane", "Umami House", "Bamboo Garden", "Tokyo Alley", "Sakura Table"],
        cuisines=[["japanese", "thai"], ["chinese", "thai"], ["japanese"]], vibes=[["fine_dining"], ["rooftop"], ["quiet"]],
        diets=[["veg", "egg", "nonveg", "vegan"]], prices=["2500_5000"], hours=("12:00", "23:00"),
        allergy=["dairy", "gluten"],
        highlights=["Veg sushi platter", "Thai green curry", "Bao trio", "Matcha cheesecake"],
        blurb="Small plates made for sharing."),
    "north_indian": dict(
        names=["Dilli Darbar Kitchen", "Tandoor Tales", "The Spice Route House", "Rasoi Courtyard", "Punjab Junction"],
        cuisines=[["north_indian", "mughlai"], ["north_indian"]], vibes=[["live_music"], ["cosy"]],
        diets=[["veg", "egg", "nonveg"], ["veg", "egg", "nonveg", "jain"]], prices=["1000_2500"], hours=("12:00", "23:00"),
        allergy=["seafood", "soy"],
        highlights=["Dal makhani", "Galouti kebab", "Butter naan basket", "Paan kulfi"],
        blurb="Rich curries, warm naan and ghazals on weekends."),
    "street_food": dict(
        names=["Chaat Galli", "Food Truck Park", "Night Market Bazaar"],
        cuisines=[["street_food"], ["street_food", "chinese"]], vibes=[["outdoorsy", "games"], ["outdoorsy"]],
        diets=[["veg", "egg", "nonveg"], ["veg", "jain"]], prices=["lt1000"], hours=("17:00", "23:30"), allergy=["seafood"],
        highlights=["Pani puri", "Momos", "Kulhad chai", "Mango lassi"],
        blurb="Wander, snack, repeat."),
    "healthy": dict(
        names=["Green Bowl Co.", "Sprout & Sage", "Kale Yeah"],
        cuisines=[["healthy"], ["healthy", "cafe_bakery"]], vibes=[["quiet"], ["outdoorsy"]],
        diets=[["veg", "egg", "nonveg", "vegan", "jain"]], prices=["1000_2500"], hours=("08:00", "21:00"),
        allergy=["nuts", "dairy", "gluten", "seafood", "soy", "egg"],
        highlights=["Millet Buddha bowl", "Cold-pressed juices", "Vegan brownie", "Quinoa salad"],
        blurb="Fresh, light and fully allergy-aware."),
    "garden": dict(
        names=["The Garden Courtyard", "Bougainvillea Cafe", "Treehouse Kitchen"],
        cuisines=[["cafe_bakery", "continental"], ["healthy", "continental"]], vibes=[["outdoorsy", "cosy"]],
        diets=[["veg", "egg", "nonveg", "vegan"]], prices=["1000_2500"], hours=("09:00", "22:00"), allergy=["nuts", "gluten"],
        highlights=["Garden brunch platter", "Wood-fired sourdough", "Iced hibiscus tea"],
        blurb="Tables under the trees, fairy lights at night."),
    "games": dict(
        names=["Dice & Dosa", "Checkmate Cafe", "The Game Room"],
        cuisines=[["cafe_bakery", "continental"], ["south_indian", "cafe_bakery"]], vibes=[["games"], ["games", "cosy"]],
        diets=[["veg", "egg", "nonveg"]], prices=["1000_2500"], hours=("11:00", "23:00"), allergy=["seafood"],
        highlights=["300+ board games", "Loaded fries", "Cold coffee", "Waffles"],
        blurb="Board games break the ice better than small talk."),
    "mexican": dict(
        names=["Casa Calavera", "Taco Libre"],
        cuisines=[["mexican"]], vibes=[["live_music"], ["live_music", "games"]],
        diets=[["veg", "egg", "nonveg", "vegan"]], prices=["1000_2500"], hours=("12:00", "23:30"), allergy=["nuts", "gluten"],
        highlights=["Jackfruit tacos", "Churros", "Elote", "Horchata"],
        blurb="Tacos, music and a little noise."),
    "fine_dining": dict(
        names=["Aurum", "The Gilded Spoon", "Saffron & Silk", "Maison Ivy"],
        cuisines=[["continental", "north_indian"], ["continental", "italian"]], vibes=[["fine_dining"], ["fine_dining", "quiet"]],
        diets=[["veg", "egg", "nonveg", "vegan", "jain"]], prices=["gt5000"], hours=("19:00", "23:30"),
        allergy=["nuts", "dairy", "gluten", "seafood", "soy", "egg"],
        highlights=["Seven-course tasting menu", "Chef's table", "Sommelier pairing", "Saffron crème brûlée"],
        blurb="For the date you want to remember."),
}
COST = {"lt1000": (600, 900), "1000_2500": (1200, 2200), "2500_5000": (2800, 4500), "gt5000": (5500, 8000)}


def slug(name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")


def generate(seed: int = 7) -> list[dict]:
    rng = random.Random(seed)
    venues = []
    for cat, c in CATEGORIES.items():
        for name in c["names"]:
            area = rng.choice(list(AREAS))
            lat, lon = AREAS[area]
            price = rng.choice(c["prices"])
            lo, hi = COST[price]
            venues.append({
                "id": slug(name),
                "name": name,
                "category": cat,
                "area": area,
                "address": f"{rng.randint(1, 450)}, {rng.choice(ROADS)}, {area}, Bengaluru",
                "city": "Bengaluru",
                "cityKey": "bengaluru",
                "lat": round(lat + rng.uniform(-0.008, 0.008), 5),
                "lon": round(lon + rng.uniform(-0.008, 0.008), 5),
                "tz": "Asia/Kolkata",
                "utcOffsetMinutes": 330,
                "cuisines": rng.choice(c["cuisines"]),
                "vibes": rng.choice(c["vibes"]),
                "dietOptions": rng.choice(c["diets"]),
                "allergyFriendly": sorted(rng.sample(c["allergy"], rng.randint(1, len(c["allergy"])))),
                "priceBand": price,
                "costForTwo": rng.randrange(lo, hi + 1, 100),
                "rating": round(rng.uniform(3.8, 4.8), 1),
                "opens": c["hours"][0],
                "closes": c["hours"][1],
                "closedOn": [1] if cat == "south_indian" and rng.random() < 0.4 else [],
                "highlights": rng.sample(c["highlights"], min(3, len(c["highlights"]))),
                "description": c["blurb"],
                "sample": True,
                "isPartner": False,
            })
    return venues


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--project")
    ap.add_argument("--emulator")
    args = ap.parse_args()

    venues = generate()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    # Compact on purpose: Flutter decodes assets over 50 KB in a background isolate.
    OUT.write_text(json.dumps({"city": "Bengaluru", "sample": True, "venues": venues},
                              ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{len(venues)} venues -> {OUT.relative_to(ROOT)}")

    if args.project:
        if args.emulator:
            os.environ["FIRESTORE_EMULATOR_HOST"] = args.emulator
        import firebase_admin
        from firebase_admin import firestore

        firebase_admin.initialize_app(options={"projectId": args.project})
        db = firestore.client()
        batch = db.batch()
        for v in venues:
            batch.set(db.document(f"venues/{v['id']}"), {k: x for k, x in v.items() if k != "id"})
        batch.commit()
        print(f"Wrote {len(venues)} venues to project {args.project}")


if __name__ == "__main__":
    main()
