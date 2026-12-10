"""Two ready-made demo accounts in a real Firebase project.

    python tools/seed/seed_demo_accounts.py --project starlit-dev           # create (or reset) them
    python tools/seed/seed_demo_accounts.py --project starlit-dev --wipe    # remove them
    python tools/seed/seed_demo_accounts.py --dry-run                       # just show what would be written

  Asha   +91 99999 00001   code 123456
  Karan  +91 99999 00002   code 123456

They're matched with each other, have chatted, went on a first date (so Day Out
is unlocked, with a plan ready), and have a second date coming up (so flowers &
chocolates can be added). Log in as Asha on one phone and Karan on another to
try everything live, both sides: chat, date invites, Day Out editing.

ONE-TIME: in the Firebase console, open Authentication → Sign-in method →
Phone → "Phone numbers for testing" and add both numbers with code 123456.
Test numbers get no SMS and work on any device.

Needs: the venues and activities seeded first (seed_venues.py / seed_activities.py),
and credentials (GOOGLE_APPLICATION_CREDENTIALS=path/to/service-account.json).
Times are relative to when you run it, so re-run it to "reset" the demo
(e.g. after the second date has passed).
"""
from __future__ import annotations

import argparse
import json
import sys
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from itinerary.engine import generate, taste_of  # noqa: E402
from kundli_engine import compute_kundli  # noqa: E402
from kundli_engine.tables import NAKSHATRA_NAMES  # noqa: E402
from matching.feed import ENGINE_VERSION, pair_id, score  # noqa: E402
from planner.venues import format_slot, slots_for_day  # noqa: E402
from seed_users import sealed_birth  # noqa: E402

IST = ZoneInfo("Asia/Kolkata")
RASHI_EN = ("Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo",
            "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces")
BENGALURU = {"name": "Bengaluru", "region": "Karnataka", "countryCode": "IN", "tz": "Asia/Kolkata"}

ACCOUNTS = [
    {
        "uid": "demo_asha", "phone": "+919999900001",
        "profile": {
            "name": "Asha", "gender": "woman", "interestedIn": ["men"], "age": 27, "photos": [],
            "bio": "Sunday markets, filter coffee and long walks. Will judge you by your playlist.",
            "foodPrefs": {"diet": "nonveg", "cuisines": ["italian", "south_indian", "cafe_bakery"], "drink": "coffee",
                          "sweetTooth": "high", "allergies": []},
            "datePrefs": {"budget": "1000_2500", "vibes": ["cosy", "outdoorsy", "live_music"],
                          "times": ["brunch", "evening"]},
            "littleThings": {"flowers": ["sunflowers", "tulips"], "chocolates": ["dark", "hazelnut"],
                             "hobbies": ["photography", "reading", "music", "travel"]},
            "city": {**BENGALURU, "lat": 12.9719, "lon": 77.6412},
            "maxDistanceKm": 25, "ageMin": 24, "ageMax": 33,
            "onboardingStep": 5, "onboardingComplete": True, "kundliReady": True,
        },
        "birth": {"year": 1999, "month": 3, "day": 14, "hour": 10, "minute": 30, "timeUnknown": False,
                  "place": {**BENGALURU, "lat": 12.9716, "lon": 77.5946}},
    },
    {
        "uid": "demo_karan", "phone": "+919999900002",
        "profile": {
            "name": "Karan", "gender": "man", "interestedIn": ["women"], "age": 28, "photos": [],
            "bio": "Weekend cyclist, weekday coder. I make a mean masala chai.",
            "foodPrefs": {"diet": "veg", "cuisines": ["south_indian", "italian", "asian"], "drink": "chai",
                          "sweetTooth": "medium", "allergies": []},
            "datePrefs": {"budget": "1000_2500", "vibes": ["outdoorsy", "games", "cosy"],
                          "times": ["brunch", "afternoon"]},
            "littleThings": {"flowers": ["none"], "chocolates": ["dark"],
                             "hobbies": ["photography", "fitness", "music", "trekking"]},
            "city": {**BENGALURU, "lat": 12.9352, "lon": 77.6245},
            "maxDistanceKm": 25, "ageMin": 23, "ageMax": 32,
            "onboardingStep": 5, "onboardingComplete": True, "kundliReady": True,
        },
        "birth": {"year": 1998, "month": 8, "day": 22, "hour": 18, "minute": 45, "timeUnknown": False,
                  "place": {"name": "Mysuru", "region": "Karnataka", "countryCode": "IN",
                            "lat": 12.2958, "lon": 76.6394, "tz": "Asia/Kolkata"}},
    },
]
PHONES = {a["uid"]: a["phone"] for a in ACCOUNTS}
FIRST_DATE, SECOND_DATE = "demo_first_date", "demo_second_date"


def _local(day: date, hour: int, minute: int) -> datetime:
    return datetime(day.year, day.month, day.day, hour, minute, tzinfo=IST)


def _bookable(venue: dict, now: datetime, from_days: int, hour: int = 19, minute: int = 30):
    today = now.astimezone(IST).date()
    for i in range(from_days, 14):
        day = today + timedelta(days=i)
        slot = _local(day, hour, minute).astimezone(timezone.utc)
        if slot in slots_for_day(venue, day, now):
            return slot
    return None


def _venue_snapshot(v: dict) -> dict:
    keys = ("name", "area", "priceBand", "costForTwo", "lat", "lon", "tz", "address")
    return {"id": v["id"], **{k: v.get(k) for k in keys}}


def build(now: datetime) -> dict[str, dict]:
    """Every Firestore document of the demo, keyed by path. Times are relative to `now`."""
    venues = json.loads((ROOT / "assets/data/venues_bengaluru.json").read_text(encoding="utf-8"))["venues"]
    activities = json.loads((ROOT / "assets/data/activities_bengaluru.json").read_text(encoding="utf-8"))["activities"]
    by_id = {v["id"]: v for v in venues}
    docs: dict[str, dict] = {}
    kundlis = {}

    for acc in ACCOUNTS:
        uid, b = acc["uid"], acc["birth"]
        p = b["place"]
        k = compute_kundli(b["year"], b["month"], b["day"], b["hour"], b["minute"], p["tz"], p["lat"], p["lon"])
        kundlis[uid] = k.to_dict()
        docs[f"users/{uid}"] = {**acc["profile"], "createdAt": now - timedelta(days=14)}
        docs[f"users/{uid}/private/birth"] = sealed_birth(uid, b)
        docs[f"users/{uid}/private/kundli"] = kundlis[uid]
        docs[f"users/{uid}/private/stars"] = {"moonSign": RASHI_EN[k.moon.rashi],
                                             "nakshatra": NAKSHATRA_NAMES[k.moon.nakshatra],
                                             "birthTimeApprox": k.birth_time_approx}

    asha, karan = ACCOUNTS[0], ACCOUNTS[1]
    a, k = asha["uid"], karan["uid"]
    pid = pair_id(a, k)
    vibe = score(asha["profile"], kundlis[a], karan["profile"], kundlis[k])
    matched_at = now - timedelta(days=10)
    for x, y in ((a, k), (k, a)):
        docs[f"swipes/{x}/outgoing/{y}"] = {"action": "like", "percent": vibe["percent"], "at": matched_at}

    # The first date: done, 5 days ago. The second: coming up, a dinner.
    first_venue = by_id.get("bean-bloom") or venues[0]
    first_slot = _local(now.astimezone(IST).date() - timedelta(days=5), 18, 0).astimezone(timezone.utc)
    dinner = next(((v, s) for v in venues if v.get("category") in ("italian", "rooftop", "garden")
                   if (s := _bookable(v, now, 2)) is not None), None)
    people = {a: {"name": "Asha", "photo": None}, k: {"name": "Karan", "photo": None}}
    users = sorted((a, k))
    docs[f"dates/{FIRST_DATE}"] = {
        "pairId": pid, "users": users, "people": people, "venueId": first_venue["id"],
        "venue": _venue_snapshot(first_venue), "slot": first_slot, "proposedBy": k, "status": "completed",
        "history": [{"by": k, "action": "proposed", "slot": first_slot}, {"by": a, "action": "accepted", "slot": first_slot}],
        "reminders": {"24h": True, "2h": True, "after": True}, "metConfirmations": {a: True, k: True},
        "completedAt": first_slot + timedelta(hours=4),
        "createdAt": now - timedelta(days=8), "updatedAt": first_slot + timedelta(hours=4),
    }
    if dinner:
        venue, slot = dinner
        docs[f"dates/{SECOND_DATE}"] = {
            "pairId": pid, "users": users, "people": people, "venueId": venue["id"],
            "venue": _venue_snapshot(venue), "slot": slot, "proposedBy": a, "status": "accepted",
            "history": [{"by": a, "action": "proposed", "slot": slot}, {"by": k, "action": "accepted", "slot": slot}],
            "reminders": {}, "createdAt": now - timedelta(days=2), "updatedAt": now - timedelta(days=2),
        }

    # The conversation so far (oldest first).
    def ago(days: int, hour: int, minute: int) -> datetime:
        return _local(now.astimezone(IST).date() - timedelta(days=days), hour, minute).astimezone(timezone.utc)

    chat = [
        (k, "Hey Asha! A fellow filter coffee person, I see ☕", ago(9, 20, 5), "text", None),
        (a, "Guilty. Though I'll fight anyone who says cold brew is better.", ago(9, 20, 12), "text", None),
        (k, f"Ha, no fights here. Have you been to {first_venue['name']}?", ago(9, 20, 15), "text", None),
        (a, "Never! I've heard great things.", ago(9, 20, 21), "text", None),
        (k, f"Date invite: {first_venue['name']}, {format_slot(first_slot)} ✨", ago(8, 19, 2), "date_invite", FIRST_DATE),
        (a, f"Said yes! See you at {first_venue['name']} 🎉", ago(8, 19, 30), "date_update", FIRST_DATE),
        (a, "That was so much fun. Same time next week? 😄", ago(4, 22, 10), "text", None),
        (k, "You both said you met 💕 Day Out is unlocked 🗺️", ago(4, 22, 14), "date_update", FIRST_DATE),
    ]
    if dinner:
        chat += [
            (a, f"Date invite: {dinner[0]['name']}, {format_slot(dinner[1])} ✨", ago(2, 21, 0), "date_invite", SECOND_DATE),
            (k, f"Said yes! See you at {dinner[0]['name']} 🎉", ago(2, 21, 6), "date_update", SECOND_DATE),
        ]
    chat.append((k, "I made us a Day Out plan for Saturday. Change anything you like!", ago(1, 18, 40), "text", None))
    for i, (sender, text, at, kind, date_id) in enumerate(chat):
        msg = {"senderId": sender, "text": text, "type": kind, "createdAt": at, "seeded": True}
        if date_id:
            msg["dateId"] = date_id
        docs[f"chats/{pid}/messages/demo_{i:02d}"] = msg
    last = chat[-1]

    docs[f"pairs/{pid}"] = {
        "users": users, "people": people, "matchPercent": vibe["percent"], "tag": vibe["tag"],
        "dayOutUnlocked": True, "firstDateId": FIRST_DATE, "unlockedAt": ago(4, 22, 14),
        "engine": ENGINE_VERSION, "completedBy": a,
        "lastMessage": last[1], "lastSenderId": last[0], "lastMessageAt": last[2],
        "unread": {a: 1, k: 0}, "readAt": {k: last[2]}, "createdAt": matched_at,
    }

    # Karan's Day Out plan for the coming Saturday.
    today = now.astimezone(IST).date()
    saturday = next(today + timedelta(days=i) for i in range(2, 9) if (today + timedelta(days=i)).isoweekday() == 6)
    inputs = {"date": saturday.isoformat(), "start": "11:00", "end": "21:00", "mood": "artsy", "budget": "comfy"}
    stops = generate(inputs, taste_of(asha["profile"]), taste_of(karan["profile"]), venues, activities)
    docs[f"dayOuts/{pid}"] = {
        "pairId": pid, "users": users, "people": people, "inputs": inputs, "stops": stops, "bookings": {},
        "version": 1, "lastChange": {"by": k, "kind": "generate", "summary": "planned your Day Out", "at": ago(1, 18, 35)},
        "updatedBy": k, "updatedAt": ago(1, 18, 35), "createdAt": ago(1, 18, 35), "lastNotifiedAt": ago(1, 18, 35),
    }
    return docs


def _auth_users(project_auth) -> None:
    for acc in ACCOUNTS:
        uid, phone, name = acc["uid"], acc["phone"], acc["profile"]["name"]
        try:
            project_auth.get_user(uid)
            project_auth.update_user(uid, phone_number=phone, display_name=name)
        except project_auth.UserNotFoundError:
            project_auth.create_user(uid=uid, phone_number=phone, display_name=name)


def write(project: str, now: datetime) -> None:
    import firebase_admin
    from firebase_admin import auth, firestore

    firebase_admin.initialize_app(options={"projectId": project})
    db = firestore.client()
    _wipe_docs(db)
    _auth_users(auth)
    docs = build(now)
    batch = db.batch()
    for path, data in docs.items():
        batch.set(db.document(path), data)
    batch.commit()
    print(f"Wrote {len(docs)} documents and 2 sign-ins to {project}.")
    print("Now add the test numbers in the Firebase console (Authentication → Sign-in method → Phone):")
    for acc in ACCOUNTS:
        print(f"  {acc['phone']}  code 123456   ({acc['profile']['name']})")


def _wipe_docs(db) -> int:
    """Everything the demo accounts own or made, so a re-run starts clean."""
    uids = [a["uid"] for a in ACCOUNTS]
    pid = pair_id(*uids)
    n = 0
    refs = [db.document(f"pairs/{pid}"), db.document(f"dayOuts/{pid}"),
            db.document(f"dates/{FIRST_DATE}"), db.document(f"dates/{SECOND_DATE}")]
    for m in db.collection(f"chats/{pid}/messages").stream():
        refs.append(m.reference)
    for uid in uids:
        refs += [db.document(f"users/{uid}"), *(db.document(f"users/{uid}/private/{s}") for s in
                                                ("birth", "kundli", "stars", "fcm"))]
        refs += [s.reference for s in db.collection(f"swipes/{uid}/outgoing").stream()]
        refs += [o.reference for o in db.collection(f"users/{uid}/orders").stream()]
    from google.cloud.firestore_v1.base_query import FieldFilter

    for d in db.collection("dates").where(filter=FieldFilter("pairId", "==", pid)).stream():
        refs.append(d.reference)
    for ref in refs:
        ref.delete()
        n += 1
    return n


def wipe(project: str) -> None:
    import firebase_admin
    from firebase_admin import auth, firestore

    firebase_admin.initialize_app(options={"projectId": project})
    n = _wipe_docs(firestore.client())
    for acc in ACCOUNTS:
        try:
            auth.delete_user(acc["uid"])
        except auth.UserNotFoundError:
            pass
    print(f"Removed the demo accounts ({n} documents).")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--project", help="Firebase project id")
    ap.add_argument("--wipe", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    now = datetime.now(timezone.utc)
    if args.dry_run or not args.project:
        docs = build(now)
        for path in docs:
            print(path)
        print(f"{len(docs)} documents (dry run; pass --project to write them)")
    elif args.wipe:
        wipe(args.project)
    else:
        write(args.project, now)


if __name__ == "__main__":
    main()
