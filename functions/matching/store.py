"""Storage boundary for matching. FirestoreStore is used in production;
tests use tests/fakes.py:InMemoryStore with the same methods.

Collections
  users/{uid}                           public profile
  users/{uid}/private/kundli            engine values (server only)
  users/{uid}/private/birth             raw birth details (owner + server)
  swipes/{uid}/outgoing/{targetUid}     {action, percent, at}  (owner read, server write)
  pairs/{pairId}                        mutual likes (members read; members may only reset their own unread/readAt)
  chats/{pairId}/messages/{id}          {senderId, text, type, createdAt}  (members create, rules-validated)
  users/{uid}/private/fcm               {tokens: [...]}  push tokens (owner write, server read)
  venues/{venueId}                      places to go (signed-in read, admin write)
  dates/{dateId}                        invites + plans (members read, server write; see planner/dates.py)
  shopItems/{itemId}                    flowers + chocolates catalogue (signed-in read, admin write)
  users/{uid}/orders/{dateId}           the buyer's surprise for a date (buyer read only, server write)
  venueFeedback/{dateId}_{uid}          private after-date feedback (server only)
  activities/{id}                       things to do for Day Out (public read, server write)
  dayOuts/{pairId}                      the pair's shared Day Out plan (members read + edit stops)
  blocks/{uid}/users/{otherUid}         written both ways when blocking (Phase 9)
"""
from __future__ import annotations

from typing import Optional, Protocol


class Store(Protocol):
    def get_profile(self, uid: str) -> Optional[dict]: ...
    def get_kundli(self, uid: str) -> Optional[dict]: ...
    def query_candidates(self, genders: list[str], age_lo: int, age_hi: int, limit: int) -> list[tuple[str, dict]]: ...
    def get_kundlis(self, uids: list[str]) -> dict[str, dict]: ...
    def swiped_ids(self, uid: str) -> set[str]: ...
    def blocked_ids(self, uid: str) -> set[str]: ...

    def record_swipe(self, uid: str, target: str, action: str, percent: Optional[int],
                     pair_id: str, pair: dict) -> Optional[str]:
        """Atomically save the swipe. If it's a like and `target` already liked
        `uid`, create the pair (once). Returns the pair id if they're matched."""
        ...

    def births_on(self, month: int, day: int) -> list[tuple[str, int]]: ...
    def set_age(self, uid: str, age: int) -> None: ...

    def get_pair(self, pair_id: str) -> Optional[dict]: ...
    def update_pair_after_message(self, pair_id: str, *, last_message: str, sender: str, recipient: str) -> None:
        """Set lastMessage/lastSenderId/lastMessageAt and add 1 to unread[recipient]."""
        ...

    # --- Phase 4: dates
    def get_venue(self, venue_id: str) -> Optional[dict]: ...
    def active_dates(self, pair_id: str, now) -> list[tuple[str, dict]]: ...
    def create_date(self, date: dict, message: dict) -> str:
        """Atomically create the date and post `message` (+dateId) in the pair's chat."""
        ...
    def get_date(self, date_id: str) -> Optional[dict]: ...
    def update_date(self, date_id: str, updates: dict, message: dict) -> None: ...
    def accepted_dates_between(self, start, end) -> list[tuple[str, dict]]: ...
    def mark_reminded(self, date_id: str, kind: str) -> None: ...

    # --- Phase 5: flowers & chocolates
    def get_shop_items(self, ids: list[str]) -> dict[str, dict]: ...
    def get_order(self, uid: str, date_id: str) -> Optional[dict]: ...
    def set_order(self, uid: str, date_id: str, order: dict) -> None: ...
    def update_order_if_exists(self, uid: str, date_id: str, updates: dict) -> None: ...

    # --- Phase 6: first-date check-in
    def record_met(self, date_id: str, uid: str, met: bool) -> dict[str, bool]:
        """Atomically set metConfirmations[uid]; return everyone's answers so far."""
        ...
    def save_feedback(self, date_id: str, uid: str, feedback: dict) -> None: ...
    def unlock_day_out(self, pair_id: str, date_id: str, at) -> None: ...

    # --- Phase 9: trust & safety
    def get_birth_doc(self, uid: str) -> Optional[dict]: ...
    def set_birth_doc(self, uid: str, doc: dict) -> None: ...
    def delete_birth_data(self, uid: str) -> None: ...
    def births_tagged(self, tag: str) -> list[tuple[str, dict]]: ...
    def moderate_message(self, pair_id: str, message_id: str, updates: dict) -> None: ...
    def remove_photo(self, uid: str, bucket: str, path: str) -> None: ...
    def add_notice(self, uid: str, notice: dict) -> None: ...
    def add_report(self, report: dict) -> str: ...
    def reports_by(self, uid: str, since) -> int: ...
    def reports_against(self, uid: str, since) -> list[dict]: ...
    def reports_made(self, uid: str) -> list[dict]: ...
    def anonymise_reports_by(self, uid: str) -> None: ...
    def block(self, uid: str, target: str, at) -> None: ...
    def unblock(self, uid: str, target: str) -> None: ...
    def close_pair(self, pair_id: str, by: str, at) -> None: ...
    def suspend_user(self, uid: str, reason: str, at) -> None: ...
    def get_verification(self, uid: str) -> Optional[dict]: ...
    def set_verification(self, uid: str, doc: dict) -> None: ...
    def set_verified(self, uid: str, verified: bool) -> None: ...
    def file_exists(self, path: str) -> bool: ...
    def get_safety_config(self) -> dict: ...
    def get_stars(self, uid: str) -> Optional[dict]: ...
    def get_consents(self, uid: str) -> Optional[dict]: ...
    def pairs_of(self, uid: str) -> list[tuple[str, dict]]: ...
    def messages_by(self, uid: str) -> list[dict]: ...
    def dates_of(self, uid: str) -> list[tuple[str, dict]]: ...
    def orders_of(self, uid: str) -> list[dict]: ...
    def anonymise_in_pair(self, pair_id: str, uid: str) -> None: ...
    def redact_messages_by(self, uid: str) -> None: ...
    def delete_day_outs_of(self, uid: str) -> None: ...
    def delete_user_data(self, uid: str) -> None: ...
    def delete_files(self, prefix: str) -> None: ...
    def delete_auth_user(self, uid: str) -> None: ...

    # --- Phase 10: beta feedback & error reports
    def add_feedback(self, doc: dict) -> None: ...
    def feedback_count_since(self, uid: str, since) -> int: ...
    def bump_client_error(self, fingerprint: str, sample: dict) -> None: ...

    # --- Phase 7: Day Out planner
    def venues_in(self, city_key: str) -> list[dict]: ...
    def activities_in(self, city_key: str) -> list[dict]: ...
    def get_day_out(self, pair_id: str) -> Optional[dict]: ...
    def put_day_out(self, pair_id: str, doc: dict) -> None: ...
    def update_day_out(self, pair_id: str, fn) -> None:
        """Transaction: fn(current doc) -> field updates ({} = nothing to write)."""
        ...
    def patch_day_out(self, pair_id: str, updates: dict) -> None: ...
    def post_message(self, pair_id: str, message: dict) -> None: ...


class FirestoreStore:
    def __init__(self, db):
        self.db = db

    def get_profile(self, uid):
        snap = self.db.document(f"users/{uid}").get()
        return snap.to_dict() if snap.exists else None

    def get_kundli(self, uid):
        snap = self.db.document(f"users/{uid}/private/kundli").get()
        return snap.to_dict() if snap.exists else None

    def query_candidates(self, genders, age_lo, age_hi, limit):
        from google.cloud.firestore_v1.base_query import FieldFilter

        # Composite index: onboardingComplete, kundliReady, gender, age (firestore.indexes.json)
        q = (
            self.db.collection("users")
            .where(filter=FieldFilter("onboardingComplete", "==", True))
            .where(filter=FieldFilter("kundliReady", "==", True))
            .where(filter=FieldFilter("gender", "in", genders))
            .where(filter=FieldFilter("age", ">=", age_lo))
            .where(filter=FieldFilter("age", "<=", age_hi))
            .limit(limit)
        )
        return [(s.id, s.to_dict()) for s in q.stream()]

    def get_kundlis(self, uids):
        if not uids:
            return {}
        refs = [self.db.document(f"users/{u}/private/kundli") for u in uids]
        return {s.reference.parent.parent.id: s.to_dict() for s in self.db.get_all(refs) if s.exists}

    def _ids(self, path):
        return {s.id for s in self.db.collection(path).select([]).stream()}

    def swiped_ids(self, uid):
        return self._ids(f"swipes/{uid}/outgoing")

    def blocked_ids(self, uid):
        return self._ids(f"blocks/{uid}/users")

    def record_swipe(self, uid, target, action, percent, pair_id, pair):
        from firebase_admin import firestore

        mine = self.db.document(f"swipes/{uid}/outgoing/{target}")
        theirs = self.db.document(f"swipes/{target}/outgoing/{uid}")
        pair_ref = self.db.document(f"pairs/{pair_id}")

        @firestore.transactional
        def run(tx):
            their_snap = theirs.get(transaction=tx)
            pair_snap = pair_ref.get(transaction=tx)
            tx.set(mine, {"action": action, "percent": percent, "at": firestore.SERVER_TIMESTAMP})
            if action != "like":
                return None
            if pair_snap.exists:
                return pair_id
            if their_snap.exists and (their_snap.to_dict() or {}).get("action") == "like":
                tx.set(pair_ref, {**pair, "createdAt": firestore.SERVER_TIMESTAMP,
                                  "lastMessageAt": firestore.SERVER_TIMESTAMP})
                return pair_id
            return None

        return run(self.db.transaction())

    def births_on(self, month, day):
        from google.cloud.firestore_v1.base_query import FieldFilter

        q = (
            self.db.collection_group("private")
            .where(filter=FieldFilter("month", "==", month))
            .where(filter=FieldFilter("day", "==", day))
        )
        out = []
        for s in q.stream():
            data = s.to_dict() or {}
            if s.id == "birth" and isinstance(data.get("year"), int):
                out.append((s.reference.parent.parent.id, data["year"]))
        return out

    def set_age(self, uid, age):
        self.db.document(f"users/{uid}").set({"age": age}, merge=True)

    def get_pair(self, pair_id):
        snap = self.db.document(f"pairs/{pair_id}").get()
        return snap.to_dict() if snap.exists else None

    def update_pair_after_message(self, pair_id, *, last_message, sender, recipient):
        from firebase_admin import firestore
        from google.cloud.firestore_v1 import Increment

        self.db.document(f"pairs/{pair_id}").update({
            "lastMessage": last_message,
            "lastSenderId": sender,
            "lastMessageAt": firestore.SERVER_TIMESTAMP,
            f"unread.{recipient}": Increment(1),
        })

    # --- Phase 4: dates
    def get_venue(self, venue_id):
        snap = self.db.document(f"venues/{venue_id}").get()
        return snap.to_dict() if snap.exists else None

    def active_dates(self, pair_id, now):
        from google.cloud.firestore_v1.base_query import FieldFilter

        q = (self.db.collection("dates")
             .where(filter=FieldFilter("pairId", "==", pair_id))
             .where(filter=FieldFilter("status", "in", ["proposed", "accepted"])))
        return [(s.id, s.to_dict()) for s in q.stream() if s.to_dict()["slot"] > now]

    def _message(self, pair_id, message, date_id):
        from firebase_admin import firestore

        ref = self.db.collection(f"chats/{pair_id}/messages").document()
        return ref, {**message, "dateId": date_id, "createdAt": firestore.SERVER_TIMESTAMP}

    def create_date(self, date, message):
        from firebase_admin import firestore

        ref = self.db.collection("dates").document()
        msg_ref, msg = self._message(date["pairId"], message, ref.id)
        batch = self.db.batch()
        batch.set(ref, {**date, "createdAt": firestore.SERVER_TIMESTAMP, "updatedAt": firestore.SERVER_TIMESTAMP})
        batch.set(msg_ref, msg)
        batch.commit()
        return ref.id

    def get_date(self, date_id):
        snap = self.db.document(f"dates/{date_id}").get()
        return snap.to_dict() if snap.exists else None

    def update_date(self, date_id, updates, message):
        from firebase_admin import firestore

        ref = self.db.document(f"dates/{date_id}")
        pair_id = ref.get().to_dict()["pairId"]
        msg_ref, msg = self._message(pair_id, message, date_id)
        batch = self.db.batch()
        batch.update(ref, {**updates, "updatedAt": firestore.SERVER_TIMESTAMP})
        batch.set(msg_ref, msg)
        batch.commit()

    def accepted_dates_between(self, start, end):
        from google.cloud.firestore_v1.base_query import FieldFilter

        # Composite index: status ASC, slot ASC
        q = (self.db.collection("dates")
             .where(filter=FieldFilter("status", "==", "accepted"))
             .where(filter=FieldFilter("slot", ">=", start))
             .where(filter=FieldFilter("slot", "<=", end)))
        return [(s.id, s.to_dict()) for s in q.stream()]

    def mark_reminded(self, date_id, kind):
        self.db.document(f"dates/{date_id}").update({f"reminders.{kind}": True})

    # --- Phase 5: flowers & chocolates
    def get_shop_items(self, ids):
        if not ids:
            return {}
        refs = [self.db.document(f"shopItems/{i}") for i in ids]
        return {s.id: s.to_dict() for s in self.db.get_all(refs) if s.exists}

    def get_order(self, uid, date_id):
        snap = self.db.document(f"users/{uid}/orders/{date_id}").get()
        return snap.to_dict() if snap.exists else None

    def set_order(self, uid, date_id, order):
        from firebase_admin import firestore

        self.db.document(f"users/{uid}/orders/{date_id}").set(
            {**order, "updatedAt": firestore.SERVER_TIMESTAMP}, merge=True)

    def update_order_if_exists(self, uid, date_id, updates):
        from firebase_admin import firestore

        ref = self.db.document(f"users/{uid}/orders/{date_id}")
        if ref.get().exists:
            ref.update({**updates, "updatedAt": firestore.SERVER_TIMESTAMP})

    # --- Phase 6: first-date check-in
    def record_met(self, date_id, uid, met):
        from firebase_admin import firestore

        ref = self.db.document(f"dates/{date_id}")

        @firestore.transactional
        def run(tx):
            snap = ref.get(transaction=tx)
            answers = dict((snap.to_dict() or {}).get("metConfirmations") or {})
            answers[uid] = met
            tx.update(ref, {f"metConfirmations.{uid}": met, "updatedAt": firestore.SERVER_TIMESTAMP})
            return answers

        return run(self.db.transaction())

    def save_feedback(self, date_id, uid, feedback):
        self.db.document(f"venueFeedback/{date_id}_{uid}").set({**feedback, "uid": uid, "dateId": date_id})

    def unlock_day_out(self, pair_id, date_id, at):
        ref = self.db.document(f"pairs/{pair_id}")
        current = ref.get().to_dict() or {}
        if current.get("dayOutUnlocked"):
            return  # first date already counted
        ref.update({"dayOutUnlocked": True, "firstDateId": date_id, "unlockedAt": at})

    # --- Phase 7: Day Out planner
    def _city(self, collection, city_key):
        from google.cloud.firestore_v1.base_query import FieldFilter

        q = self.db.collection(collection).where(filter=FieldFilter("cityKey", "==", city_key))
        return [{**d.to_dict(), "id": d.id} for d in q.stream()]

    def venues_in(self, city_key):
        return self._city("venues", city_key)

    def activities_in(self, city_key):
        return self._city("activities", city_key)

    def get_day_out(self, pair_id):
        snap = self.db.document(f"dayOuts/{pair_id}").get()
        return snap.to_dict() if snap.exists else None

    def put_day_out(self, pair_id, doc):
        self.db.document(f"dayOuts/{pair_id}").set(doc)

    def update_day_out(self, pair_id, fn):
        from firebase_admin import firestore

        ref = self.db.document(f"dayOuts/{pair_id}")

        @firestore.transactional
        def run(tx):
            snap = ref.get(transaction=tx)
            updates = fn(snap.to_dict() or {})
            if updates:
                tx.update(ref, updates)

        run(self.db.transaction())

    def patch_day_out(self, pair_id, updates):
        self.db.document(f"dayOuts/{pair_id}").update(updates)

    def post_message(self, pair_id, message):
        from firebase_admin import firestore

        self.db.collection(f"chats/{pair_id}/messages").add({**message, "createdAt": firestore.SERVER_TIMESTAMP})

    # --- Phase 9: trust & safety
    def _ff(self):
        from google.cloud.firestore_v1.base_query import FieldFilter

        return FieldFilter

    def get_birth_doc(self, uid):
        snap = self.db.document(f"users/{uid}/private/birth").get()
        return snap.to_dict() if snap.exists else None

    def set_birth_doc(self, uid, doc):
        from firebase_admin import firestore

        self.db.document(f"users/{uid}/private/birth").set({**doc, "updatedAt": firestore.SERVER_TIMESTAMP})

    def delete_birth_data(self, uid):
        batch = self.db.batch()
        for d in ("birth", "kundli", "stars"):
            batch.delete(self.db.document(f"users/{uid}/private/{d}"))
        batch.set(self.db.document(f"users/{uid}"), {"kundliReady": False}, merge=True)
        batch.commit()

    def births_tagged(self, tag):
        q = self.db.collection_group("private").where(filter=self._ff()("bdayTag", "==", tag))
        return [(s.reference.parent.parent.id, s.to_dict() or {}) for s in q.stream() if s.id == "birth"]

    def moderate_message(self, pair_id, message_id, updates):
        self.db.document(f"chats/{pair_id}/messages/{message_id}").update(updates)

    def remove_photo(self, uid, bucket, path):
        from firebase_admin import firestore, storage

        try:
            storage.bucket(bucket).blob(path).delete()
        except Exception:  # already gone
            pass
        ref = self.db.document(f"users/{uid}")
        photos = (ref.get().to_dict() or {}).get("photos") or []
        enc = path.replace("/", "%2F")
        keep = [u for u in photos if path not in u and enc not in u]
        if keep != photos:
            ref.update({"photos": keep, "updatedAt": firestore.SERVER_TIMESTAMP})

    def add_notice(self, uid, notice):
        from firebase_admin import firestore

        self.db.document(f"users/{uid}/private/notices").set(
            {"items": firestore.ArrayUnion([notice]), "updatedAt": firestore.SERVER_TIMESTAMP}, merge=True)

    def add_report(self, report):
        _, ref = self.db.collection("reports").add(report)
        return ref.id

    def reports_by(self, uid, since):
        q = self.db.collection("reports").where(filter=self._ff()("reporter", "==", uid)).where(
            filter=self._ff()("createdAt", ">=", since))
        return sum(1 for _ in q.stream())

    def reports_against(self, uid, since):
        q = self.db.collection("reports").where(filter=self._ff()("target", "==", uid)).where(
            filter=self._ff()("createdAt", ">=", since))
        return [d.to_dict() for d in q.stream()]

    def reports_made(self, uid):
        return [d.to_dict() for d in self.db.collection("reports").where(filter=self._ff()("reporter", "==", uid)).stream()]

    def anonymise_reports_by(self, uid):
        for d in self.db.collection("reports").where(filter=self._ff()("reporter", "==", uid)).stream():
            d.reference.update({"reporter": "deleted-user"})

    def block(self, uid, target, at):
        # Each side stores the other's first name so Settings can list it after
        # the match (and its people summary) is gone.
        def name(u):
            return (self.db.document(f"users/{u}").get().to_dict() or {}).get("name", "")

        batch = self.db.batch()
        batch.set(self.db.document(f"blocks/{uid}/users/{target}"), {"by": uid, "at": at, "name": name(target)})
        batch.set(self.db.document(f"blocks/{target}/users/{uid}"), {"by": uid, "at": at, "name": name(uid)})
        batch.commit()

    def unblock(self, uid, target):
        mine = self.db.document(f"blocks/{uid}/users/{target}")
        theirs = self.db.document(f"blocks/{target}/users/{uid}")
        if ((mine.get().to_dict() or {}).get("by")) == uid:
            mine.delete()
            if ((theirs.get().to_dict() or {}).get("by")) == uid:
                theirs.delete()

    def close_pair(self, pair_id, by, at):
        self.db.document(f"pairs/{pair_id}").update({"closed": True, "closedBy": by, "closedAt": at})

    def suspend_user(self, uid, reason, at):
        self.db.document(f"users/{uid}").set({"suspended": True}, merge=True)
        self.db.document(f"users/{uid}/private/moderation").set(
            {"suspended": True, "reason": reason, "at": at}, merge=True)

    def get_verification(self, uid):
        snap = self.db.document(f"verifications/{uid}").get()
        return snap.to_dict() if snap.exists else None

    def set_verification(self, uid, doc):
        self.db.document(f"verifications/{uid}").set(doc)

    def set_verified(self, uid, verified):
        self.db.document(f"users/{uid}").set({"verified": verified}, merge=True)
        for pid, _ in self.pairs_of(uid):
            self.db.document(f"pairs/{pid}").update({f"people.{uid}.verified": verified})

    def file_exists(self, path):
        from firebase_admin import storage

        return storage.bucket().blob(path).exists()

    def get_safety_config(self):
        snap = self.db.document("config/safety").get()
        return snap.to_dict() or {} if snap.exists else {}

    def get_stars(self, uid):
        snap = self.db.document(f"users/{uid}/private/stars").get()
        return snap.to_dict() if snap.exists else None

    def get_consents(self, uid):
        snap = self.db.document(f"users/{uid}/private/consents").get()
        return snap.to_dict() if snap.exists else None

    def pairs_of(self, uid):
        q = self.db.collection("pairs").where(filter=self._ff()("users", "array_contains", uid))
        return [(d.id, d.to_dict() or {}) for d in q.stream()]

    def messages_by(self, uid):
        q = self.db.collection_group("messages").where(filter=self._ff()("senderId", "==", uid)).limit(5000)
        return [{"pairId": d.reference.parent.parent.id, "text": (d.to_dict() or {}).get("text"),
                 "at": (d.to_dict() or {}).get("createdAt")} for d in q.stream()]

    def dates_of(self, uid):
        q = self.db.collection("dates").where(filter=self._ff()("users", "array_contains", uid))
        return [(d.id, d.to_dict() or {}) for d in q.stream()]

    def orders_of(self, uid):
        return [{"dateId": d.id, **(d.to_dict() or {})} for d in self.db.collection(f"users/{uid}/orders").stream()]

    def anonymise_in_pair(self, pair_id, uid):
        self.db.document(f"pairs/{pair_id}").update({f"people.{uid}": {"name": "Deleted user", "photo": None}})

    def redact_messages_by(self, uid):
        q = self.db.collection_group("messages").where(filter=self._ff()("senderId", "==", uid))
        batch, n = self.db.batch(), 0
        for d in q.stream():
            batch.update(d.reference, {"text": "Message deleted", "redacted": True})
            n += 1
            if n % 400 == 0:
                batch.commit()
                batch = self.db.batch()
        batch.commit()

    def delete_day_outs_of(self, uid):
        for d in self.db.collection("dayOuts").where(filter=self._ff()("users", "array_contains", uid)).stream():
            d.reference.delete()

    def delete_user_data(self, uid):
        for path in (f"users/{uid}", f"swipes/{uid}", f"blocks/{uid}", f"verifications/{uid}"):
            self.db.recursive_delete(self.db.document(path))

    def delete_files(self, prefix):
        from firebase_admin import storage

        for blob in storage.bucket().list_blobs(prefix=prefix):
            blob.delete()

    # --- Phase 10
    def add_feedback(self, doc):
        self.db.collection("feedback").add(doc)

    def feedback_count_since(self, uid, since):
        from google.cloud.firestore_v1.base_query import FieldFilter

        q = (self.db.collection("feedback").where(filter=FieldFilter("uid", "==", uid))
             .where(filter=FieldFilter("createdAt", ">=", since)))
        return q.count().get()[0][0].value

    def bump_client_error(self, fingerprint, sample):
        from firebase_admin import firestore as fs

        ref = self.db.document(f"clientErrors/{fingerprint}")
        first = not ref.get(["count"]).exists
        ref.set({
            "message": sample["message"], "stack": sample["stack"], "fatal": sample["fatal"],
            "platforms": fs.ArrayUnion([sample["platform"]]), "builds": fs.ArrayUnion([sample["appBuild"]]),
            "count": fs.Increment(1), "lastAt": sample["at"], "lastUid": sample["uid"],
            **({"firstAt": sample["at"], "status": "open"} if first else {}),
        }, merge=True)

    def delete_auth_user(self, uid):
        from firebase_admin import auth

        try:
            auth.delete_user(uid)
        except auth.UserNotFoundError:
            pass
