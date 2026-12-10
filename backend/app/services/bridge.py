"""The link to the app's data in Firestore.

Reads: the date a booking is for (who's on it, where, when), the caller's
flowers & chocolates order, the shop catalogue's vendors.
Writes (webhooks -> FastAPI -> Firestore): booking status on the date, payment
status on the order, and a venue QR check-in counting as "We met".
"""
from __future__ import annotations

from datetime import datetime
from typing import Optional, Protocol


class Bridge(Protocol):
    def get_date(self, date_id: str) -> Optional[dict]: ...
    def get_order(self, uid: str, date_id: str) -> Optional[dict]: ...
    def shop_vendors(self) -> dict[str, str]: ...          # itemId -> vendor
    def booking_changed(self, booking: dict) -> None: ...
    def gift_payment_changed(self, uid: str, date_id: str, payment: dict) -> None: ...
    def checked_in(self, booking: dict, at: datetime) -> None: ...
    def partner_venue_changed(self, venue: dict) -> None: ...
    # Trust & safety review (Phase 9)
    def pending_verifications(self) -> list[dict]: ...
    def review_verification(self, uid: str, approve: bool, reason: str, reviewer: str, at: datetime) -> None: ...
    def open_reports(self) -> list[dict]: ...
    def resolve_report(self, report_id: str, action: str, note: str, reviewer: str, at: datetime) -> None: ...
    # Beta (Phase 10)
    def beta_feedback(self) -> list[dict]: ...
    def set_feedback_status(self, feedback_id: str, status: str) -> None: ...
    def client_errors(self) -> list[dict]: ...
    def set_error_status(self, error_id: str, status: str) -> None: ...
    def get_app_config(self) -> dict: ...
    def set_app_config(self, config: dict) -> None: ...


REPORT_ACTIONS = ("dismiss", "warn", "suspend", "unsuspend")
WARNING_TEXT = ("Someone reported a conversation with you. Please keep to our community guidelines: "
                "be kind, never ask for money, and respect a no.")


FEEDBACK_STATUSES = ("new", "planned", "done", "wontfix")
ERROR_STATUSES = ("open", "fixed", "ignored")


class NullBridge:
    """No Firestore (local runs): reads find nothing, writes are dropped."""

    def beta_feedback(self):
        return []

    def set_feedback_status(self, feedback_id, status):
        pass

    def client_errors(self):
        return []

    def set_error_status(self, error_id, status):
        pass

    def get_app_config(self):
        return {}

    def set_app_config(self, config):
        pass

    def pending_verifications(self):
        return []

    def review_verification(self, uid, approve, reason, reviewer, at):
        pass

    def open_reports(self):
        return []

    def resolve_report(self, report_id, action, note, reviewer, at):
        pass

    def get_date(self, date_id):
        return None

    def get_order(self, uid, date_id):
        return None

    def shop_vendors(self):
        return {}

    def booking_changed(self, booking):
        pass

    def gift_payment_changed(self, uid, date_id, payment):
        pass

    def checked_in(self, booking, at):
        pass

    def partner_venue_changed(self, venue):
        pass


class FirestoreBridge:
    def __init__(self, project_id: str):
        import firebase_admin
        from firebase_admin import firestore

        if not firebase_admin._apps:
            firebase_admin.initialize_app(options={"projectId": project_id} if project_id else None)
        self.db = firestore.client()
        self._fs = firestore

    def get_date(self, date_id):
        snap = self.db.document(f"dates/{date_id}").get()
        return snap.to_dict() if snap.exists else None

    def get_order(self, uid, date_id):
        snap = self.db.document(f"users/{uid}/orders/{date_id}").get()
        return snap.to_dict() if snap.exists else None

    def shop_vendors(self):
        return {d.id: (d.to_dict() or {}).get("vendor", "") for d in self.db.collection("shopItems").stream()}

    def booking_changed(self, booking):
        if not booking.get("dateId"):
            return
        self.db.document(f"dates/{booking['dateId']}").update({
            "tableBooking": {k: booking[k] for k in (
                "id", "status", "depositPaise", "payUrl", "qrUrl", "refundPaise", "venueConfirms") if k in booking},
            "updatedAt": self._fs.SERVER_TIMESTAMP,
        })

    def gift_payment_changed(self, uid, date_id, payment):
        self.db.document(f"users/{uid}/orders/{date_id}").set({"payment": payment}, merge=True)

    def checked_in(self, booking, at):
        """A venue scan counts as both people saying "We met" (Phase 6 rules)."""
        date_id = booking.get("dateId")
        if not date_id:
            return
        date_ref = self.db.document(f"dates/{date_id}")
        db, fs = self.db, self._fs

        @fs.transactional
        def run(tx):
            snap = date_ref.get(transaction=tx)
            d = snap.to_dict() or {}
            if d.get("status") not in ("accepted", "completed"):
                return False
            users = d.get("users") or []
            pair_ref = db.document(f"pairs/{d['pairId']}")
            pair = (pair_ref.get(transaction=tx).to_dict() or {})
            tx.update(date_ref, {"status": "completed", "completedAt": at, "checkedInAt": at,
                                 **{f"metConfirmations.{u}": True for u in users}})
            if not pair.get("dayOutUnlocked"):
                tx.update(pair_ref, {"dayOutUnlocked": True, "firstDateId": date_id, "unlockedAt": at})
            return d.get("status") == "accepted"

        if run(db.transaction()):
            db.collection(f"chats/{booking['pairId']}/messages").add({
                "senderId": (booking.get("users") or [""])[0], "type": "date_update", "dateId": date_id,
                "text": "Checked in at the venue 💕 Day Out is unlocked 🗺️", "createdAt": fs.SERVER_TIMESTAMP,
            })

    # ---- Trust & safety review (Phase 9). Mirrors functions/safety/verify.py and reports.py.
    def _name(self, uid):
        snap = self.db.document(f"users/{uid}").get()
        return (snap.to_dict() or {}).get("name", "(deleted)") if snap.exists else "(deleted)"

    def _signed(self, path, minutes=15):
        from datetime import timedelta

        from firebase_admin import storage

        return storage.bucket().blob(path).generate_signed_url(expiration=timedelta(minutes=minutes), method="GET")

    def pending_verifications(self):
        from google.cloud.firestore_v1.base_query import FieldFilter

        q = self.db.collection("verifications").where(filter=FieldFilter("status", "==", "pending")).limit(50)
        out = []
        for snap in q.stream():
            v = snap.to_dict() or {}
            prof = self.db.document(f"users/{snap.id}").get().to_dict() or {}
            out.append({"uid": snap.id, "name": prof.get("name", ""), "pose": v.get("pose", ""),
                        "submittedAt": v.get("submittedAt"),
                        "selfieUrl": self._signed(f"verifications/{snap.id}/{v.get('requestId')}.jpg"),
                        "photos": list(prof.get("photos") or [])[:3]})
        return out

    def _notice(self, uid, text, kind, at):
        self.db.document(f"users/{uid}/private/notices").set(
            {"items": self._fs.ArrayUnion([{"kind": kind, "text": text, "at": at}])}, merge=True)

    def review_verification(self, uid, approve, reason, reviewer, at):
        ref = self.db.document(f"verifications/{uid}")
        v = ref.get().to_dict() or {}
        if v.get("status") != "pending":
            return
        ref.update({"status": "approved" if approve else "rejected", "reviewedAt": at, "reviewer": reviewer,
                    "reason": "" if approve else reason[:200]})
        self.db.document(f"users/{uid}").set({"verified": approve}, merge=True)
        from google.cloud.firestore_v1.base_query import FieldFilter

        for pair in self.db.collection("pairs").where(filter=FieldFilter("users", "array_contains", uid)).stream():
            pair.reference.update({f"people.{uid}.verified": approve})
        from firebase_admin import storage

        for blob in storage.bucket().list_blobs(prefix=f"verifications/{uid}/"):
            blob.delete()  # the selfie is only kept until it's checked
        self._notice(uid, "You're verified ✓ Your badge now shows on your profile." if approve else
                     f"We couldn't verify your selfie{': ' + reason if reason else ''}. You can try again in an hour.",
                     "verification", at)

    def open_reports(self):
        from google.cloud.firestore_v1.base_query import FieldFilter

        q = self.db.collection("reports").where(filter=FieldFilter("status", "==", "open")).limit(100)
        out = []
        for snap in q.stream():
            r = snap.to_dict() or {}
            out.append({**r, "id": snap.id, "targetName": self._name(r.get("target", "")),
                        "reporterName": "Starlit (automatic)" if r.get("reporter") == "system" else self._name(r.get("reporter", ""))})
        return sorted(out, key=lambda r: (r.get("priority") != "urgent", str(r.get("createdAt"))))

    def resolve_report(self, report_id, action, note, reviewer, at):
        ref = self.db.document(f"reports/{report_id}")
        r = ref.get().to_dict() or {}
        target = r.get("target")
        if action in ("suspend", "unsuspend") and target:
            self.db.document(f"users/{target}").set({"suspended": action == "suspend"}, merge=True)
        if action == "warn" and target:
            self._notice(target, WARNING_TEXT, "warning", at)
        ref.update({"status": "closed", "action": action, "note": note[:500], "reviewer": reviewer, "closedAt": at})

    # ---- Beta (Phase 10)
    def beta_feedback(self):
        q = self.db.collection("feedback").order_by("createdAt", direction="DESCENDING").limit(200)
        return [{**(snap.to_dict() or {}), "id": snap.id} for snap in q.stream()]

    def set_feedback_status(self, feedback_id, status):
        self.db.document(f"feedback/{feedback_id}").update({"status": status})

    def client_errors(self):
        q = self.db.collection("clientErrors").order_by("count", direction="DESCENDING").limit(100)
        return [{**(snap.to_dict() or {}), "id": snap.id} for snap in q.stream()]

    def set_error_status(self, error_id, status):
        self.db.document(f"clientErrors/{error_id}").update({"status": status})

    def get_app_config(self):
        return self.db.document("config/app").get().to_dict() or {}

    def set_app_config(self, config):
        self.db.document("config/app").set(config, merge=True)

    def partner_venue_changed(self, venue):
        self.db.document(f"venues/{venue['id']}").set({
            "partner": venue["active"], "depositPaise": venue["depositPaise"], "autoConfirm": venue["autoConfirm"],
        }, merge=True)


class RecordingBridge(NullBridge):
    """For tests: canned reads, recorded writes."""

    def pending_verifications(self):
        return list(self.verifications)

    def review_verification(self, uid, approve, reason, reviewer, at):
        self.writes.append(("verification", uid, approve, reason))

    def open_reports(self):
        return list(self.reports)

    def beta_feedback(self):
        return list(self.feedback)

    def set_feedback_status(self, feedback_id, status):
        self.writes.append(("feedback", feedback_id, status))

    def client_errors(self):
        return list(self.errors)

    def set_error_status(self, error_id, status):
        self.writes.append(("error", error_id, status))

    def get_app_config(self):
        return dict(self.app_config)

    def set_app_config(self, config):
        self.app_config.update(config)

    def resolve_report(self, report_id, action, note, reviewer, at):
        self.writes.append(("report", report_id, action))

    def __init__(self):
        self.dates: dict[str, dict] = {}
        self.orders: dict[tuple[str, str], dict] = {}
        self.vendors: dict[str, str] = {}
        self.writes: list[tuple] = []
        self.verifications: list[dict] = []
        self.reports: list[dict] = []
        self.feedback: list[dict] = []
        self.errors: list[dict] = []
        self.app_config: dict = {}

    def get_date(self, date_id):
        return self.dates.get(date_id)

    def get_order(self, uid, date_id):
        return self.orders.get((uid, date_id))

    def shop_vendors(self):
        return dict(self.vendors)

    def booking_changed(self, booking):
        self.writes.append(("booking", booking["id"], booking["status"]))

    def gift_payment_changed(self, uid, date_id, payment):
        self.writes.append(("gift", f"{uid}/{date_id}", payment["status"]))

    def checked_in(self, booking, at):
        self.writes.append(("checked_in", booking["id"], booking.get("dateId")))

    def partner_venue_changed(self, venue):
        self.writes.append(("venue", venue["id"], venue["active"]))
