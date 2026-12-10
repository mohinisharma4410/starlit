"""Sample things to do for Day Out (Phase 7), in the launch city (Bengaluru).

    python tools/seed/seed_activities.py                       # (re)writes assets/data/activities_bengaluru.json
    python tools/seed/seed_activities.py --project starlit-dev # also writes them to Firestore `activities`

Like the sample venues, the names are FICTIONAL (sample: true), placed in real
neighbourhoods with realistic hours and prices. Ids used here:
  interests: hobby ids from profile_options.dart (reading, music, travel, ...)
  vibes:     date-vibe ids from profile_options.dart (outdoorsy, quiet, ...)
  moods:     Day Out moods  chill | adventurous | foodie | artsy
  bestTimes: morning | afternoon | sunset | evening
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "data" / "activities_bengaluru.json"

AREAS = {
    "Indiranagar": (12.9737, 77.6404), "Koramangala": (12.9290, 77.6261), "HSR Layout": (12.9102, 77.6455),
    "Jayanagar": (12.9313, 77.5828), "Whitefield": (12.9710, 77.7462), "Malleshwaram": (13.0015, 77.5646),
    "MG Road": (12.9731, 77.6035), "Church Street": (12.9746, 77.6092), "JP Nagar": (12.9073, 77.5899),
    "Frazer Town": (12.9955, 77.6107), "Hebbal": (13.0353, 77.5939), "Basavanagudi": (12.9425, 77.5698),
    "BTM Layout": (12.9099, 77.6107), "Sadashivanagar": (13.0068, 77.5813),
}

KIND_EMOJI = {
    "park": "🌳", "lake": "🦆", "museum": "🏛️", "gallery": "🖼️", "market": "🛍️", "workshop": "🏺",
    "games": "🎳", "viewpoint": "🌇", "music": "🎶", "walk": "🚶", "bookstore": "📚", "cinema": "🎬",
    "sports": "🏸",
}

# name, kind, area, (dlat, dlon), hours, closedOn, minutes, costForTwo, interests, vibes, moods, bestTimes, outdoor, blurb
SPOTS = [
    ("Banyan Grove Gardens", "park", "Basavanagudi", (0.004, 0.003), ("06:00", "19:00"), [], 75, 0,
     ["photography", "fitness", "travel"], ["outdoorsy", "quiet"], ["chill"], ["morning", "afternoon"], True,
     "Shady lawns, a glasshouse and the city's oldest trees."),
    ("Silver Oak Park", "park", "MG Road", (0.006, -0.004), ("06:00", "18:00"), [], 60, 0,
     ["fitness", "reading", "photography"], ["outdoorsy", "quiet"], ["chill"], ["morning", "afternoon"], True,
     "Wide avenues of trees right in the middle of town."),
    ("Kingfisher Lake Promenade", "lake", "Hebbal", (0.003, 0.004), ("06:00", "19:30"), [], 60, 0,
     ["photography", "fitness", "travel"], ["outdoorsy", "quiet"], ["chill", "adventurous"], ["morning", "sunset"], True,
     "A boardwalk round the water, with birds at golden hour."),
    ("Pebble Lake Walk", "lake", "HSR Layout", (-0.004, 0.002), ("05:30", "20:00"), [], 45, 0,
     ["fitness", "photography"], ["outdoorsy"], ["chill"], ["morning", "sunset"], True,
     "A quiet loop around the lake, busy with joggers at dawn."),
    ("Hilltop Sunset Point", "viewpoint", "Sadashivanagar", (0.003, -0.002), ("06:00", "19:30"), [], 60, 100,
     ["photography", "trekking", "travel"], ["outdoorsy", "rooftop"], ["adventurous", "chill"], ["sunset"], True,
     "A short climb to a rock with the whole skyline at sunset."),
    ("Skyline Terrace Deck", "viewpoint", "Indiranagar", (0.002, 0.003), ("16:00", "23:00"), [], 60, 600,
     ["photography", "music"], ["rooftop"], ["chill"], ["sunset", "evening"], False,
     "An open terrace for watching the city lights come on."),
    ("City Heritage Museum", "museum", "MG Road", (-0.003, 0.002), ("10:00", "17:30"), [1], 90, 200,
     ["travel", "reading", "art"], ["quiet"], ["artsy", "chill"], ["morning", "afternoon"], False,
     "Old Bengaluru in maps, photographs and a very large clock."),
    ("Science & Stars Hall", "museum", "Hebbal", (-0.004, -0.003), ("10:00", "18:00"), [1], 90, 300,
     ["reading", "gaming", "travel"], ["quiet", "games"], ["adventurous", "artsy"], ["morning", "afternoon"], False,
     "Hands-on exhibits and a planetarium show every hour."),
    ("Indigo Wall Gallery", "gallery", "Church Street", (0.001, -0.002), ("11:00", "20:00"), [1], 60, 0,
     ["art", "photography"], ["quiet", "cosy"], ["artsy"], ["afternoon", "evening"], False,
     "Small, bright rooms of work by young local artists."),
    ("Monsoon Arts Collective", "gallery", "Malleshwaram", (0.003, 0.002), ("10:30", "19:00"), [1], 60, 100,
     ["art", "reading"], ["quiet"], ["artsy", "chill"], ["morning", "afternoon"], False,
     "A converted old house with prints, textiles and a reading nook."),
    ("Clay & Kiln Studio", "workshop", "Indiranagar", (-0.003, -0.002), ("11:00", "20:00"), [], 120, 2400,
     ["art", "cooking"], ["cosy", "quiet"], ["artsy"], ["afternoon", "evening"], False,
     "A two-hour pottery class for two. You take your cups home."),
    ("Little Spice Cooking Class", "workshop", "Koramangala", (0.002, 0.003), ("10:00", "18:00"), [], 120, 2800,
     ["cooking", "travel"], ["cosy"], ["foodie", "artsy"], ["morning", "afternoon"], False,
     "Cook (and eat) three regional dishes with a home chef."),
    ("Salsa Basics Hour", "workshop", "HSR Layout", (0.003, -0.002), ("17:00", "22:00"), [], 60, 1200,
     ["dancing", "music", "fitness"], ["live_music", "games"], ["adventurous"], ["evening"], False,
     "A beginners' dance class. No experience needed, just good shoes."),
    ("Paper Lantern Craft Corner", "workshop", "Jayanagar", (-0.002, 0.003), ("11:00", "19:00"), [1], 90, 1500,
     ["art", "reading"], ["cosy", "quiet"], ["artsy", "chill"], ["afternoon"], False,
     "Make block-printed tote bags or paper lanterns together."),
    ("Old Town Flower Market", "market", "Basavanagudi", (-0.003, -0.003), ("06:00", "13:00"), [], 45, 300,
     ["photography", "travel", "cooking"], ["outdoorsy"], ["foodie", "artsy"], ["morning"], True,
     "Mountains of marigolds and jasmine, best before noon."),
    ("Thindi Street Food Lane", "market", "Basavanagudi", (0.002, -0.004), ("17:00", "23:00"), [], 60, 600,
     ["cooking", "travel"], ["outdoorsy"], ["foodie", "adventurous"], ["evening"], True,
     "A whole street of dosa, chaat and sweets stalls. Go hungry."),
    ("Sunday Makers Market", "market", "Whitefield", (0.003, 0.002), ("10:00", "20:00"), [], 75, 800,
     ["art", "cooking", "photography"], ["outdoorsy", "live_music"], ["foodie", "artsy"], ["afternoon", "evening"], True,
     "Local makers, small-batch food and a little stage."),
    ("Strike Zone Bowling", "games", "Koramangala", (-0.003, -0.002), ("11:00", "23:00"), [], 75, 1400,
     ["gaming", "fitness"], ["games"], ["adventurous"], ["afternoon", "evening"], False,
     "Twelve lanes, retro arcade machines and very loud shoes."),
    ("Dice & Dragons Board Game Cafe", "games", "Jayanagar", (0.003, -0.002), ("12:00", "23:00"), [], 90, 800,
     ["gaming", "reading"], ["games", "cosy"], ["chill"], ["afternoon", "evening"], False,
     "Five hundred board games and staff who'll teach you any of them."),
    ("Escape Room 42", "games", "Indiranagar", (0.004, -0.003), ("11:00", "22:00"), [], 75, 2000,
     ["gaming", "reading"], ["games"], ["adventurous"], ["afternoon", "evening"], False,
     "Sixty minutes, one locked room, two people who'll learn a lot about each other."),
    ("Box Cricket Arena", "sports", "BTM Layout", (0.002, 0.003), ("07:00", "23:00"), [], 60, 1000,
     ["cricket", "fitness"], ["games", "outdoorsy"], ["adventurous"], ["morning", "evening"], True,
     "A floodlit net for two-person cricket. Loser buys dessert."),
    ("Shuttle Court Club", "sports", "JP Nagar", (-0.002, 0.002), ("06:00", "22:00"), [], 60, 600,
     ["fitness"], ["games"], ["adventurous"], ["morning", "evening"], False,
     "Book a badminton court by the hour, racquets included."),
    ("Rocky Ridge Bouldering", "sports", "Whitefield", (-0.003, -0.003), ("07:00", "21:00"), [1], 90, 1600,
     ["fitness", "trekking"], ["games"], ["adventurous"], ["morning", "afternoon", "evening"], False,
     "Indoor climbing walls with a beginners' lesson included."),
    ("Blue Note Listening Room", "music", "Church Street", (-0.002, 0.002), ("18:00", "23:30"), [], 90, 1200,
     ["music", "dancing"], ["live_music", "cosy"], ["chill", "artsy"], ["evening"], False,
     "Live jazz and acoustic sets in a small, warm room."),
    ("Open Air Amphitheatre", "music", "Malleshwaram", (-0.003, 0.003), ("17:00", "22:00"), [], 90, 800,
     ["music", "dancing", "art"], ["live_music", "outdoorsy"], ["artsy", "adventurous"], ["evening"], True,
     "Weekend gigs, theatre and poetry under the stars."),
    ("Chapter One Bookstore", "bookstore", "Church Street", (0.002, 0.001), ("10:00", "21:00"), [], 45, 0,
     ["reading", "art"], ["quiet", "cosy"], ["chill", "artsy"], ["morning", "afternoon", "evening"], False,
     "Three floors of books. Pick one for each other."),
    ("Second Shelf Book Cafe", "bookstore", "Malleshwaram", (-0.001, -0.003), ("09:00", "21:00"), [], 60, 300,
     ["reading"], ["quiet", "cosy"], ["chill"], ["morning", "afternoon"], False,
     "Secondhand books and a window seat that fits two."),
    ("Starlight Classic Cinema", "cinema", "MG Road", (0.002, -0.002), ("10:00", "23:30"), [], 150, 900,
     ["movies"], ["cosy"], ["chill"], ["afternoon", "evening"], False,
     "A single-screen classic showing new films and old favourites."),
    ("Rooftop Movie Nights", "cinema", "Koramangala", (0.004, 0.001), ("18:30", "23:30"), [], 150, 1200,
     ["movies", "music"], ["rooftop", "outdoorsy"], ["chill"], ["evening"], True,
     "Bean bags, blankets and a big screen under the sky."),
    ("Heritage Lanes Walk", "walk", "Basavanagudi", (0.004, -0.001), ("07:00", "18:00"), [], 90, 0,
     ["travel", "photography", "reading"], ["outdoorsy", "quiet"], ["artsy", "chill"], ["morning", "afternoon"], True,
     "A self-guided walk past temples, old homes and a bull carved in stone."),
    ("Cantonment Cycle Trail", "walk", "Frazer Town", (0.002, 0.003), ("06:00", "18:00"), [], 90, 400,
     ["fitness", "travel", "photography"], ["outdoorsy"], ["adventurous"], ["morning"], True,
     "Rent two cycles and ride past colonial bungalows and bakeries."),
    ("Butterfly Garden Trail", "park", "JP Nagar", (0.003, -0.003), ("08:00", "17:30"), [1], 60, 100,
     ["photography", "trekking"], ["outdoorsy", "quiet"], ["chill", "adventurous"], ["morning", "afternoon"], True,
     "A short forest trail through clouds of butterflies."),
]


def generate() -> list[dict]:
    out = []
    for (name, kind, area, (dlat, dlon), (opens, closes), closed_on, minutes, cost, interests, vibes, moods,
         best, outdoor, blurb) in SPOTS:
        lat, lon = AREAS[area]
        slug = "".join(c if c.isalnum() else "-" for c in name.lower()).strip("-")
        while "--" in slug:
            slug = slug.replace("--", "-")
        out.append({
            "id": slug, "name": name, "kind": kind, "emoji": KIND_EMOJI[kind], "area": area,
            "city": "Bengaluru", "cityKey": "bengaluru",
            "lat": round(lat + dlat, 5), "lon": round(lon + dlon, 5), "tz": "Asia/Kolkata",
            "opens": opens, "closes": closes, "closedOn": closed_on, "minutes": minutes, "costForTwo": cost,
            "interests": interests, "vibes": vibes, "moods": moods, "bestTimes": best, "outdoor": outdoor,
            "description": blurb, "sample": True,
        })
    ids = [a["id"] for a in out]
    assert len(ids) == len(set(ids)), "duplicate ids"
    return out


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--project")
    ap.add_argument("--emulator")
    args = ap.parse_args()

    spots = generate()
    OUT.write_text(json.dumps({"city": "Bengaluru", "sample": True, "activities": spots},
                              ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{len(spots)} activities -> {OUT.relative_to(ROOT)} ({OUT.stat().st_size // 1024} KB)")

    if args.project:
        if args.emulator:
            os.environ["FIRESTORE_EMULATOR_HOST"] = args.emulator
        import firebase_admin
        from firebase_admin import firestore

        firebase_admin.initialize_app(options={"projectId": args.project})
        db = firestore.client()
        batch = db.batch()
        for a in spots:
            batch.set(db.document(f"activities/{a['id']}"), {k: x for k, x in a.items() if k != "id"})
        batch.commit()
        print(f"Wrote {len(spots)} activities to project {args.project}")


if __name__ == "__main__":
    main()
