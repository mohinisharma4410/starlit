"""Seed test users so the feed has people in it.

    pip install -r functions/requirements-dev.txt

    # Preview only (no Firebase): writes tools/seed/seed_preview.json and prints stats
    python tools/seed/seed_users.py --dry-run

    # Local emulator (firebase emulators:start)
    python tools/seed/seed_users.py --emulator localhost:8080 --project demo-starlit

    # Real dev project (uses your gcloud / service-account credentials)
    python tools/seed/seed_users.py --project starlit-dev

    # Remove seeded users again
    python tools/seed/seed_users.py --project starlit-dev --wipe

Every seeded user has `seeded: true` and a real kundli computed with the same
engine as production, so the % numbers are genuine. No photos (the app shows initials).
"""
from __future__ import annotations

import argparse
import json
import os
import random
import sys
from collections import Counter
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))
sys.path.insert(0, str(ROOT / "functions" / "tests"))

from kundli_engine import compute_kundli  # noqa: E402
from kundli_engine.tables import NAKSHATRA_NAMES  # noqa: E402

RASHI_EN = ("Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo",
            "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces")

# Option ids, mirrored from lib/features/profile/domain/profile_options.dart
# (tests/test_seed.py fails if these drift apart).
OPTIONS = {
    "diets": ["veg", "egg", "nonveg", "vegan", "jain"],
    "cuisines": ["north_indian", "south_indian", "street_food", "mughlai", "chinese", "italian",
                 "continental", "japanese", "thai", "mexican", "cafe_bakery", "healthy"],
    "drinks": ["coffee", "chai", "both"],
    "sweetTooth": ["low", "some", "high"],
    "allergies": ["nuts", "dairy", "gluten", "seafood", "soy", "egg"],
    "budgets": ["lt1000", "1000_2500", "2500_5000", "gt5000"],
    "vibes": ["cosy", "rooftop", "live_music", "quiet", "outdoorsy", "fine_dining", "games"],
    "times": ["brunch", "afternoon", "evening", "late"],
    "flowers": ["roses", "lilies", "sunflowers", "tulips", "orchids", "gerberas", "mixed", "none"],
    "chocolates": ["dark", "milk", "white", "hazelnut", "caramel", "fruit_nut", "truffles", "none"],
    "hobbies": ["reading", "music", "travel", "fitness", "movies", "cooking", "art", "gaming",
                "photography", "dancing", "trekking", "cricket"],
}

NAMES = {
    "woman": ["Ananya", "Meera", "Ishita", "Kavya", "Riya", "Tanvi", "Sana", "Neha", "Aditi", "Pooja",
              "Diya", "Sneha", "Priya", "Nandini", "Aisha", "Shreya", "Ira", "Zoya", "Mitali", "Rhea",
              "Anjali", "Divya", "Lavanya", "Trisha", "Simran", "Nikita", "Pallavi", "Gauri", "Ritika", "Tara"],
    "man": ["Arjun", "Rohan", "Kabir", "Vivaan", "Aditya", "Karan", "Ishaan", "Rahul", "Siddharth", "Aman",
            "Nikhil", "Varun", "Dev", "Rehan", "Arnav", "Yash", "Pranav", "Harsh", "Kunal", "Neil",
            "Manav", "Ayaan", "Rishi", "Samar", "Tushar", "Vikram", "Omkar", "Akash", "Farhan", "Jai"],
    "nonbinary": ["Ari", "Sam", "Kiran", "Noor", "Ash", "Rumi", "Sky", "Jude"],
}

BIOS = [
    "Filter coffee loyalist. Weekend trekker.", "Bookstores, rooftop sunsets and very strong chai.",
    "Will cook for you. Will also judge your spice tolerance.", "Board games and brunch, in that order.",
    "Plant parent. Sunflowers over roses, always.", "Runs half marathons for the post-race pancakes.",
    "Amateur photographer, professional over-thinker.", "Carnatic music, dosa trails and long walks.",
    "", "",
]

LAUNCH_CITIES = {
    "bengaluru": {"name": "Bengaluru", "region": "Karnataka", "countryCode": "IN", "lat": 12.9716, "lon": 77.5946},
    "pune": {"name": "Pune", "region": "Maharashtra", "countryCode": "IN", "lat": 18.5196, "lon": 73.8553},
    "mumbai": {"name": "Mumbai", "region": "Maharashtra", "countryCode": "IN", "lat": 19.0728, "lon": 72.8826},
    "delhi": {"name": "Delhi", "region": "Delhi", "countryCode": "IN", "lat": 28.6519, "lon": 77.2315},
}


def birth_places(rng: random.Random, n: int = 300) -> list[dict]:
    rows = json.loads((ROOT / "assets/data/cities.json").read_text(encoding="utf-8"))["cities"]
    india = [r for r in rows if r[2] == "IN"][:n]
    return [{"name": r[0], "region": r[1], "countryCode": r[2], "lat": r[3], "lon": r[4], "tz": r[5]} for r in india]


def pick(rng, key, lo=1, hi=3):
    opts = [o for o in OPTIONS[key] if o != "none"]
    return rng.sample(opts, rng.randint(lo, min(hi, len(opts))))


def make_user(i: int, rng: random.Random, today: date, places: list[dict], city_key: str) -> dict:
    gender = rng.choices(["woman", "man", "nonbinary"], weights=[48, 48, 4])[0]
    if gender == "nonbinary":
        wants = ["everyone"]
    else:
        wants = rng.choices([["men"] if gender == "woman" else ["women"], ["everyone"],
                             ["women"] if gender == "woman" else ["men"]], weights=[85, 10, 5])[0]
    age = rng.randint(21, 36)
    born = date(today.year - age - 1, rng.randint(1, 12), rng.randint(1, 28))
    if (born.month, born.day) <= (today.month, today.day):
        born = born.replace(year=born.year + 1)  # make `age` exact for today
    time_unknown = rng.random() < 0.15
    hour, minute = (None, None) if time_unknown else (rng.randint(0, 23), rng.randint(0, 59))
    place = rng.choice(places)

    k = compute_kundli(born.year, born.month, born.day, hour, minute, place["tz"], place["lat"], place["lon"])
    base = LAUNCH_CITIES[city_key]
    city = {**base, "lat": round(base["lat"] + rng.uniform(-0.12, 0.12), 4),
            "lon": round(base["lon"] + rng.uniform(-0.12, 0.12), 4), "tz": "Asia/Kolkata"}
    lo = max(18, age - rng.randint(3, 6))
    uid = f"seed_{i:03d}"
    profile = {
        "name": rng.choice(NAMES[gender]), "gender": gender, "interestedIn": wants,
        "bio": rng.choice(BIOS), "photos": [], "age": age,
        "foodPrefs": {"diet": rng.choice(OPTIONS["diets"]), "cuisines": pick(rng, "cuisines", 2, 4),
                      "drink": rng.choice(OPTIONS["drinks"]), "sweetTooth": rng.choice(OPTIONS["sweetTooth"]),
                      "allergies": pick(rng, "allergies", 0, 1) if rng.random() < 0.2 else []},
        "datePrefs": {"budget": rng.choice(OPTIONS["budgets"]), "vibes": pick(rng, "vibes", 1, 3),
                      "times": pick(rng, "times", 1, 2)},
        "littleThings": {"flowers": pick(rng, "flowers", 1, 2), "chocolates": pick(rng, "chocolates", 1, 2),
                         "hobbies": pick(rng, "hobbies", 2, 5)},
        "city": city, "maxDistanceKm": rng.choice([10, 25, 25, 50]),
        "ageMin": lo, "ageMax": max(lo + 4, age + rng.randint(3, 8)),
        "onboardingStep": 5, "onboardingComplete": True, "kundliReady": True, "seeded": True,
    }
    return {
        "uid": uid,
        "profile": profile,
        "birth": {"year": born.year, "month": born.month, "day": born.day, "hour": hour, "minute": minute,
                  "timeUnknown": time_unknown, "place": place},
        "kundli": k.to_dict(),
        "stars": {"moonSign": RASHI_EN[k.moon.rashi], "nakshatra": NAKSHATRA_NAMES[k.moon.nakshatra],
                  "birthTimeApprox": k.birth_time_approx},
    }


def generate(count: int, seed: int, city_key: str, today: date) -> list[dict]:
    rng = random.Random(seed)
    places = birth_places(rng)
    return [make_user(i, rng, today, places, city_key) for i in range(count)]


def preview_stats(users: list[dict]) -> dict:
    """Run the real feed logic over the seeded users to sanity-check them."""
    from fakes import InMemoryStore
    from matching import handle_get_feed

    store = InMemoryStore()
    for u in users:
        store.profiles[u["uid"]] = u["profile"]
        store.kundlis[u["uid"]] = u["kundli"]
    sizes, tops = [], []
    for u in users:
        feed = handle_get_feed(store, u["uid"])["candidates"]
        sizes.append(len(feed))
        if feed:
            tops.append(feed[0]["percent"])
    return {
        "genders": dict(Counter(u["profile"]["gender"] for u in users)),
        "feedSizeAvg": round(sum(sizes) / len(sizes), 1),
        "usersWithEmptyFeed": sum(1 for s in sizes if s == 0),
        "topMatchAvgPercent": round(sum(tops) / len(tops), 1) if tops else None,
    }


def write_firestore(users: list[dict], project: str) -> None:
    import firebase_admin
    from firebase_admin import firestore

    firebase_admin.initialize_app(options={"projectId": project})
    db = firestore.client()
    batch, n = db.batch(), 0
    for u in users:
        uid = u["uid"]
        writes = [
            (f"users/{uid}", {**u["profile"], "createdAt": firestore.SERVER_TIMESTAMP}),
            (f"users/{uid}/private/birth", sealed_birth(uid, u["birth"])),
            (f"users/{uid}/private/kundli", u["kundli"]),
            (f"users/{uid}/private/stars", u["stars"]),
        ]
        for path, data in writes:
            batch.set(db.document(path), data)
            n += 1
            if n % 400 == 0:
                batch.commit()
                batch = db.batch()
    batch.commit()
    print(f"Wrote {len(users)} users ({n} documents) to project {project}")


def wipe_firestore(project: str) -> None:
    import firebase_admin
    from firebase_admin import firestore
    from google.cloud.firestore_v1.base_query import FieldFilter

    firebase_admin.initialize_app(options={"projectId": project})
    db = firestore.client()
    snaps = list(db.collection("users").where(filter=FieldFilter("seeded", "==", True)).stream())
    for s in snaps:
        for sub in ("birth", "kundli", "stars"):
            db.document(f"users/{s.id}/private/{sub}").delete()
        for sw in db.collection(f"swipes/{s.id}/outgoing").stream():
            sw.reference.delete()
        s.reference.delete()
    print(f"Removed {len(snaps)} seeded users")


def sealed_birth(uid: str, birth: dict) -> dict:
    """Encrypted like the app's (Phase 9) when BIRTH_DATA_KEY is set; plain text otherwise (dev only)."""
    import os

    if not os.environ.get("BIRTH_DATA_KEY"):
        return birth
    from safety.crypto import load_key, seal

    return seal(birth, load_key(), uid)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--count", type=int, default=200)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--city", choices=sorted(LAUNCH_CITIES), default="bengaluru")
    ap.add_argument("--dry-run", action="store_true", help="don't touch Firebase; write a JSON preview")
    ap.add_argument("--out", default=str(Path(__file__).with_name("seed_preview.json")))
    ap.add_argument("--project", help="Firebase project id")
    ap.add_argument("--emulator", help="Firestore emulator host, e.g. localhost:8080")
    ap.add_argument("--wipe", action="store_true", help="delete previously seeded users")
    args = ap.parse_args()

    if args.emulator:
        os.environ["FIRESTORE_EMULATOR_HOST"] = args.emulator
    if not args.dry_run and not args.project:
        ap.error("--project is required unless --dry-run")
    if args.wipe:
        wipe_firestore(args.project)
        return

    users = generate(args.count, args.seed, args.city, date.today())
    print(json.dumps(preview_stats(users), indent=2))
    if args.dry_run:
        Path(args.out).write_text(json.dumps(users, indent=1, ensure_ascii=False), encoding="utf-8")
        print(f"Preview written to {args.out}")
    else:
        write_firestore(users, args.project)


if __name__ == "__main__":
    main()
