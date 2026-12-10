"""In-memory Store with the same behaviour as FirestoreStore, for tests and the seed dry-run."""
from __future__ import annotations

import copy
from typing import Optional

from kundli_engine import MoonProfile


class InMemoryStore:
    def __init__(self):
        self.profiles: dict[str, dict] = {}
        self.kundlis: dict[str, dict] = {}
        self.births: dict[str, dict] = {}
        self.swipes: dict[str, dict[str, dict]] = {}
        self.pairs: dict[str, dict] = {}
        self.blocks: dict[str, set[str]] = {}
        self.queries: list[tuple] = []
        self.venues: dict[str, dict] = {}
        self.dates: dict[str, dict] = {}
        self.messages: dict[str, list[dict]] = {}
        self.shop: dict[str, dict] = {}
        self.orders: dict[tuple[str, str], dict] = {}  # (uid, dateId) -> order
        self.feedback: dict[str, dict] = {}
        self.activities: dict[str, dict] = {}
        self.notices: dict[str, list] = {}
        self.reports: dict[str, dict] = {}
        self.block_by: dict[tuple, str] = {}
        self.suspensions: dict[str, str] = {}
        self.verifications: dict[str, dict] = {}
        self.files: set[str] = set()
        self.removed_files: list[str] = []
        self.safety_config: dict = {}
        self.consents: dict[str, dict] = {}
        self.deleted_auth: list[str] = []
        self.app_feedback: list[dict] = []
        self.client_errors: dict[str, dict] = {}
        self.day_outs: dict[str, dict] = {}

    # --- reads
    def get_profile(self, uid):
        return self.profiles.get(uid)

    def get_kundli(self, uid):
        return self.kundlis.get(uid)

    def query_candidates(self, genders, age_lo, age_hi, limit):
        self.queries.append((tuple(genders), age_lo, age_hi, limit))
        rows = [
            (u, p) for u, p in self.profiles.items()
            if p.get("onboardingComplete") and p.get("kundliReady")
            and p.get("gender") in genders and isinstance(p.get("age"), int) and age_lo <= p["age"] <= age_hi
        ]
        return rows[:limit]

    def get_kundlis(self, uids):
        return {u: self.kundlis[u] for u in uids if u in self.kundlis}

    def swiped_ids(self, uid):
        return set(self.swipes.get(uid, {}))

    def blocked_ids(self, uid):
        return set(self.blocks.get(uid, set()))

    # --- writes
    def record_swipe(self, uid, target, action, percent, pair_id, pair) -> Optional[str]:
        self.swipes.setdefault(uid, {})[target] = {"action": action, "percent": percent}
        if action != "like":
            return None
        if pair_id in self.pairs:
            return pair_id
        if self.swipes.get(target, {}).get(uid, {}).get("action") == "like":
            self.pairs[pair_id] = dict(pair)
            return pair_id
        return None

    def births_on(self, month, day):
        return [(u, b["year"]) for u, b in self.births.items() if b.get("month") == month and b.get("day") == day]

    def set_age(self, uid, age):
        self.profiles.setdefault(uid, {})["age"] = age

    def get_pair(self, pair_id):
        return self.pairs.get(pair_id)

    def update_pair_after_message(self, pair_id, *, last_message, sender, recipient):
        pair = self.pairs[pair_id]
        pair["lastMessage"] = last_message
        pair["lastSenderId"] = sender
        pair["lastMessageAt"] = "now"
        pair.setdefault("unread", {})[recipient] = pair.get("unread", {}).get(recipient, 0) + 1

    # --- Phase 4: dates
    def get_venue(self, venue_id):
        return self.venues.get(venue_id)

    def active_dates(self, pair_id, now):
        return [(i, d) for i, d in self.dates.items()
                if d["pairId"] == pair_id and d["status"] in ("proposed", "accepted") and d["slot"] > now]

    def create_date(self, date, message):
        date_id = f"date{len(self.dates) + 1}"
        self.dates[date_id] = {**date, "history": list(date.get("history", []))}
        self.messages.setdefault(date["pairId"], []).append({**message, "dateId": date_id})
        return date_id

    def get_date(self, date_id):
        d = self.dates.get(date_id)
        return dict(d) if d else None

    def update_date(self, date_id, updates, message):
        self.dates[date_id].update(updates)
        self.messages.setdefault(self.dates[date_id]["pairId"], []).append({**message, "dateId": date_id})

    def accepted_dates_between(self, start, end):
        return [(i, d) for i, d in self.dates.items() if d["status"] == "accepted" and start <= d["slot"] <= end]

    def mark_reminded(self, date_id, kind):
        self.dates[date_id].setdefault("reminders", {})[kind] = True

    # --- Phase 5: flowers & chocolates
    def get_shop_items(self, ids):
        return {i: self.shop[i] for i in ids if i in self.shop}

    def get_order(self, uid, date_id):
        o = self.orders.get((uid, date_id))
        return dict(o) if o else None

    def set_order(self, uid, date_id, order):
        self.orders[(uid, date_id)] = {**self.orders.get((uid, date_id), {}), **order}

    def update_order_if_exists(self, uid, date_id, updates):
        if (uid, date_id) in self.orders:
            self.orders[(uid, date_id)].update(updates)

    # --- Phase 6: first-date check-in
    def record_met(self, date_id, uid, met):
        answers = self.dates[date_id].setdefault("metConfirmations", {})
        answers[uid] = met
        return dict(answers)

    def save_feedback(self, date_id, uid, feedback):
        self.feedback[f"{date_id}_{uid}"] = {**feedback, "uid": uid, "dateId": date_id}

    def unlock_day_out(self, pair_id, date_id, at):
        pair = self.pairs[pair_id]
        if not pair.get("dayOutUnlocked"):
            pair.update(dayOutUnlocked=True, firstDateId=date_id, unlockedAt=at)

    # --- Phase 7: Day Out planner
    def venues_in(self, city_key):
        return [{**v, "id": i} for i, v in self.venues.items() if v.get("cityKey", "bengaluru") == city_key]

    def activities_in(self, city_key):
        return [{**a, "id": i} for i, a in self.activities.items() if a.get("cityKey", "bengaluru") == city_key]

    def get_day_out(self, pair_id):
        d = self.day_outs.get(pair_id)
        return copy.deepcopy(d) if d else None

    def put_day_out(self, pair_id, doc):
        self.day_outs[pair_id] = copy.deepcopy(doc)

    def update_day_out(self, pair_id, fn):
        updates = fn(self.get_day_out(pair_id) or {})
        if updates:
            self.patch_day_out(pair_id, updates)

    def patch_day_out(self, pair_id, updates):
        doc = self.day_outs[pair_id]
        for key, value in updates.items():  # Firestore-style dotted paths
            *path, last = key.split(".")
            target = doc
            for part in path:
                target = target.setdefault(part, {})
            target[last] = copy.deepcopy(value)

    def post_message(self, pair_id, message):
        self.messages.setdefault(pair_id, []).append(dict(message))

    # --- Phase 9: trust & safety
    def get_birth_doc(self, uid):
        b = self.births.get(uid)
        return dict(b) if b else None

    def set_birth_doc(self, uid, doc):
        self.births[uid] = dict(doc)

    def delete_birth_data(self, uid):
        self.births.pop(uid, None)
        self.kundlis.pop(uid, None)
        self.profiles.setdefault(uid, {})["kundliReady"] = False

    def births_tagged(self, tag):
        return [(u, dict(b)) for u, b in self.births.items() if b.get("bdayTag") == tag]

    def moderate_message(self, pair_id, message_id, updates):
        for m in self.messages.get(pair_id, []):
            if m.get("id") == message_id:
                m.update(updates)

    def remove_photo(self, uid, bucket, path):
        self.removed_files.append(path)
        prof = self.profiles.get(uid) or {}
        prof["photos"] = [u for u in prof.get("photos") or [] if path not in u]

    def add_notice(self, uid, notice):
        self.notices.setdefault(uid, []).append(notice)

    def add_report(self, report):
        rid = f"r{len(self.reports) + 1}"
        self.reports[rid] = dict(report)
        return rid

    def reports_by(self, uid, since):
        return sum(1 for r in self.reports.values() if r["reporter"] == uid and r["createdAt"] >= since)

    def reports_against(self, uid, since):
        return [r for r in self.reports.values() if r["target"] == uid and r["createdAt"] >= since]

    def reports_made(self, uid):
        return [r for r in self.reports.values() if r["reporter"] == uid]

    def anonymise_reports_by(self, uid):
        for r in self.reports.values():
            if r["reporter"] == uid:
                r["reporter"] = "deleted-user"

    def block(self, uid, target, at):
        self.blocks.setdefault(uid, set()).add(target)
        self.blocks.setdefault(target, set()).add(uid)
        self.block_by[(uid, target)] = uid
        self.block_by[(target, uid)] = uid

    def unblock(self, uid, target):
        if self.block_by.get((uid, target)) == uid:
            self.blocks.get(uid, set()).discard(target)
            self.blocks.get(target, set()).discard(uid)

    def close_pair(self, pair_id, by, at):
        self.pairs[pair_id].update(closed=True, closedBy=by, closedAt=at)

    def suspend_user(self, uid, reason, at):
        self.profiles.setdefault(uid, {})["suspended"] = True
        self.suspensions[uid] = reason

    def get_verification(self, uid):
        v = self.verifications.get(uid)
        return dict(v) if v else None

    def set_verification(self, uid, doc):
        self.verifications[uid] = dict(doc)

    def set_verified(self, uid, verified):
        self.profiles.setdefault(uid, {})["verified"] = verified

    def file_exists(self, path):
        return path in self.files

    def get_safety_config(self):
        return dict(self.safety_config)

    def get_stars(self, uid):
        return None

    def get_consents(self, uid):
        return self.consents.get(uid)

    def pairs_of(self, uid):
        return [(i, p) for i, p in self.pairs.items() if uid in p.get("users", [])]

    def messages_by(self, uid):
        return [{"pairId": pid, "text": m.get("text")} for pid, ms in self.messages.items() for m in ms
                if m.get("senderId") == uid]

    def dates_of(self, uid):
        return [(i, d) for i, d in self.dates.items() if uid in d.get("users", [])]

    def orders_of(self, uid):
        return [{"dateId": d, **o} for (u, d), o in self.orders.items() if u == uid]

    def anonymise_in_pair(self, pair_id, uid):
        self.pairs[pair_id].setdefault("people", {})[uid] = {"name": "Deleted user", "photo": None}

    def redact_messages_by(self, uid):
        for ms in self.messages.values():
            for m in ms:
                if m.get("senderId") == uid:
                    m.update(text="Message deleted", redacted=True)

    def delete_day_outs_of(self, uid):
        for pid in [p for p, d in self.day_outs.items() if uid in d.get("users", [])]:
            del self.day_outs[pid]

    def delete_user_data(self, uid):
        self.profiles.pop(uid, None)
        self.kundlis.pop(uid, None)
        self.births.pop(uid, None)
        self.swipes.pop(uid, None)
        self.blocks.pop(uid, None)
        self.verifications.pop(uid, None)
        for key in [k for k in self.orders if k[0] == uid]:
            del self.orders[key]

    def delete_files(self, prefix):
        self.removed_files += [f for f in self.files if f.startswith(prefix)]
        self.files = {f for f in self.files if not f.startswith(prefix)}

    def delete_auth_user(self, uid):
        self.deleted_auth.append(uid)

    # --- Phase 10
    def add_feedback(self, doc):
        self.app_feedback.append(doc)

    def feedback_count_since(self, uid, since):
        return sum(1 for f in self.app_feedback if f["uid"] == uid and f["createdAt"] >= since)

    def bump_client_error(self, fingerprint, sample):
        e = self.client_errors.setdefault(fingerprint, {"count": 0, "platforms": set(), "builds": set(),
                                                        "firstAt": sample["at"], "status": "open"})
        e["count"] += 1
        e["platforms"].add(sample["platform"])
        e["builds"].add(sample["appBuild"])
        e.update(message=sample["message"], stack=sample["stack"], fatal=sample["fatal"], lastAt=sample["at"])

    # --- helpers
    def add_user(self, uid: str, *, gender: str, wants: list[str], age: int, moon_longitude: float,
                 lat: float = 18.52, lon: float = 73.86, city: str = "Pune", radius: int = 50,
                 age_min: int = 18, age_max: int = 60, ready: bool = True, **extra) -> dict:
        m = MoonProfile.from_longitude(moon_longitude)
        self.profiles[uid] = {
            "name": uid.title(), "gender": gender, "interestedIn": wants, "age": age,
            "city": {"name": city, "region": "Maharashtra", "lat": lat, "lon": lon},
            "maxDistanceKm": radius, "ageMin": age_min, "ageMax": age_max,
            "onboardingComplete": True, "kundliReady": ready, "photos": [], **extra,
        }
        if ready:
            self.kundlis[uid] = {"rashi": m.rashi, "nakshatra": m.nakshatra, "pada": m.pada,
                                 "moonDegreeInSign": m.degree_in_sign}
        return self.profiles[uid]


class FakeNotifier:
    def __init__(self, devices: dict[str, int] | None = None):
        self.devices = devices or {}
        self.sent: list[dict] = []

    def send(self, uid, title, body, data):
        self.sent.append({"uid": uid, "title": title, "body": body, "data": data})
        return self.devices.get(uid, 1)
