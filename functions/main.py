"""Starlit Cloud Functions (Python).

`calc_kundli`: callable, invoked by the app at the end of onboarding and when
birth details are edited. It computes the Moon profile + Manglik flag and writes:
  users/{uid}/private/kundli  derived values only, server-only (clients can't read)
  users/{uid}/private/stars   friendly summary (moon sign, star), owner can read
  users/{uid}                 kundliReady = true (clients can't set this field)
Raw birth date/time/place: users/{uid}/private/birth, encrypted by save_birth (Phase 9).

Phase 9 (trust & safety, see safety/):
  `save_birth` / `get_my_birth` / `delete_birth_data`   birth details, encrypted (BIRTH_DATA_KEY secret)
  `report_user` / `block_user` / `unblock_user`         report (+block), block, unblock
  `start_verification` / `submit_verification`         selfie with a pose, reviewed in the admin panel
  `export_my_data` / `delete_my_account`                DPDP Act: see and erase your data
  `on_photo_uploaded`                                   Cloud Vision SafeSearch on profile photos
  (on_message_created also hides abusive messages and flags phone numbers / money talk)

Phase 2 (matching, see matching/feed.py):
  `get_feed`      callable: ranked candidates for the caller, sorted by match %
  `swipe`         callable: like/pass; a mutual like creates pairs/{pairId}
  `refresh_ages`  daily 00:30 IST: bumps `age` on public profiles on birthdays

Phase 7 (Day Out planner, see itinerary/):
  `generate_day_out`     callable: build (or rebuild) the pair's Day Out plan from date, times, mood, budget
  `book_day_out_stop`    callable: book the table for a meal stop at the time the plan reaches it
  `on_day_out_written`   trigger: releases bookings for removed stops; pushes "planned / suggested a change"

Phase 6 (first-date check-in, see planner/met.py):
  `confirm_met`          callable: "We met" / "It didn't happen" (+ optional private feedback);
                         both "We met" -> date completed, Day Out unlocked for the pair
  (send_date_reminders also sends the "How did it go?" push 3 hours after a date)

Phase 5 (flowers & chocolates, see shop/):
  `place_order`          callable: add / change / remove your secret surprise for a date

Phase 4 (date planner, see planner/):
  `propose_date`         callable: invite your match to a venue at a time slot
  `respond_date`         callable: accept / decline / suggest another time / cancel
  `send_date_reminders`  every 15 min: push the day before and 2 hours before

Phase 3 (chat, see matching/chat.py):
  `on_message_created`  updates the pair's last message + unread count, pushes to the other person
  `on_pair_created`     pushes "It's a match" to the person who liked first

Deploy:  firebase deploy --only functions
"""
from __future__ import annotations

import os
from datetime import datetime
from zoneinfo import ZoneInfo

from firebase_admin import firestore, initialize_app
from firebase_functions import firestore_fn, https_fn, options, scheduler_fn, storage_fn
from firebase_functions.params import SecretParam

from itinerary import handle_book_stop, handle_day_out_written, handle_generate
from kundli_engine import compute_kundli
from kundli_engine.tables import NAKSHATRA_NAMES
from planner import handle_confirm_met, handle_propose, handle_reminders, handle_respond
from ops import feedback
from safety import account, birth, reports, verify
from safety.crypto import BirthKeyMissing, load_key
from safety.photos import CloudVision, handle_photo_uploaded
from shop import handle_place_order
from matching import (
    FcmNotifier,
    FirestoreStore,
    MatchingError,
    handle_get_feed,
    handle_new_message,
    handle_new_pair,
    handle_refresh_ages,
    handle_swipe,
)

RASHI_NAMES_EN = ("Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo",
                  "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces")

initialize_app()
options.set_global_options(region="asia-south1", max_instances=10)
BIRTH_DATA_KEY = SecretParam("BIRTH_DATA_KEY")


def _require(data: dict, key: str, typ: type, lo: float | None = None, hi: float | None = None):
    value = data.get(key)
    if not isinstance(value, typ) or isinstance(value, bool):
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, f"'{key}' is required")
    if lo is not None and not (lo <= value <= hi):
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, f"'{key}' is out of range")
    return value


@https_fn.on_call()
def calc_kundli(req: https_fn.CallableRequest) -> dict:
    """Request data:
    {year, month, day, hour|null, minute|null, tz: "Asia/Kolkata", lat, lon}
    hour/minute null = "I don't know my birth time" (noon is used, profile flagged).
    """
    if req.auth is None:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAUTHENTICATED, "Sign in first")
    return handle_calc_kundli(req.auth.uid, req.data or {}, firestore.client())


def handle_calc_kundli(uid: str, data: dict, db) -> dict:
    """Plain function so it can be unit-tested with a fake db."""
    year = _require(data, "year", int, 1900, 2100)
    month = _require(data, "month", int, 1, 12)
    day = _require(data, "day", int, 1, 31)
    hour = data.get("hour")
    minute = data.get("minute")
    if hour is not None:
        hour = _require(data, "hour", int, 0, 23)
        minute = _require(data, "minute", int, 0, 59)
    tz = _require(data, "tz", str)
    lat = float(_require(data, "lat", (int, float), -90, 90))
    lon = float(_require(data, "lon", (int, float), -180, 180))

    try:
        kundli = compute_kundli(year, month, day, hour, minute, tz, lat, lon)
    except (ValueError, KeyError) as e:  # bad date or unknown time zone
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, str(e)) from e

    db.document(f"users/{uid}/private/kundli").set(
        {**kundli.to_dict(), "updatedAt": firestore.SERVER_TIMESTAMP}
    )
    db.document(f"users/{uid}/private/stars").set({
        "moonSign": RASHI_NAMES_EN[kundli.moon.rashi],
        "nakshatra": NAKSHATRA_NAMES[kundli.moon.nakshatra],
        "birthTimeApprox": kundli.birth_time_approx,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    db.document(f"users/{uid}").set({"kundliReady": True}, merge=True)
    # Only a soft flag goes back to the app; the details stay server-side.
    return {"ok": True, "birthTimeApprox": kundli.birth_time_approx}


# ------------------------------------------------------------------ Phase 2

_ERROR_CODES = {
    "failed-precondition": https_fn.FunctionsErrorCode.FAILED_PRECONDITION,
    "invalid-argument": https_fn.FunctionsErrorCode.INVALID_ARGUMENT,
    "permission-denied": https_fn.FunctionsErrorCode.PERMISSION_DENIED,
    "not-found": https_fn.FunctionsErrorCode.NOT_FOUND,
}


def _signed_in_uid(req: https_fn.CallableRequest) -> str:
    if req.auth is None:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAUTHENTICATED, "Sign in first")
    return req.auth.uid


def _as_https_error(e: MatchingError) -> https_fn.HttpsError:
    return https_fn.HttpsError(_ERROR_CODES.get(e.code, https_fn.FunctionsErrorCode.INTERNAL), e.message)


@https_fn.on_call(memory=options.MemoryOption.MB_512)
def get_feed(req: https_fn.CallableRequest) -> dict:
    uid = _signed_in_uid(req)
    try:
        data = req.data or {}
        if not isinstance(data, dict):
            data = {}
        # Old app builds send nothing and get the whole list; Phase 10 builds page.
        return handle_get_feed(FirestoreStore(firestore.client()), uid, page_size=data.get("pageSize"),
                               after=data.get("after"))
    except MatchingError as e:
        raise _as_https_error(e) from e


@https_fn.on_call()
def swipe(req: https_fn.CallableRequest) -> dict:
    """Request data: {targetUid, action: "like" | "pass"}"""
    uid = _signed_in_uid(req)
    data = req.data or {}
    try:
        return handle_swipe(FirestoreStore(firestore.client()), uid, data.get("targetUid"), data.get("action"))
    except MatchingError as e:
        raise _as_https_error(e) from e


@scheduler_fn.on_schedule(schedule="30 0 * * *", timezone=scheduler_fn.Timezone("Asia/Kolkata"),
                          secrets=[BIRTH_DATA_KEY])
def refresh_ages(event: scheduler_fn.ScheduledEvent) -> None:
    today = datetime.now(ZoneInfo("Asia/Kolkata")).date()
    handle_refresh_ages(FirestoreStore(firestore.client()), today, load_key())


# ------------------------------------------------------------------ Phase 3

@firestore_fn.on_document_created(document="chats/{pairId}/messages/{messageId}")
def on_message_created(event: firestore_fn.Event) -> None:
    if event.data is None:
        return
    db = firestore.client()
    handle_new_message(FirestoreStore(db), FcmNotifier(db), event.params["pairId"], event.data.to_dict() or {},
                       event.params.get("messageId"), _now())


@firestore_fn.on_document_created(document="pairs/{pairId}")
def on_pair_created(event: firestore_fn.Event) -> None:
    if event.data is None:
        return
    handle_new_pair(FcmNotifier(firestore.client()), event.params["pairId"], event.data.to_dict() or {})


# ------------------------------------------------------------------ Phase 4

def _now() -> datetime:
    return datetime.now(ZoneInfo("UTC"))


@https_fn.on_call()
def propose_date(req: https_fn.CallableRequest) -> dict:
    """Request data: {pairId, venueId, slot: epoch milliseconds}"""
    uid = _signed_in_uid(req)
    data = req.data or {}
    try:
        return handle_propose(FirestoreStore(firestore.client()), uid, data.get("pairId"),
                              data.get("venueId"), data.get("slot"), _now())
    except MatchingError as e:
        raise _as_https_error(e) from e


@https_fn.on_call()
def respond_date(req: https_fn.CallableRequest) -> dict:
    """Request data: {dateId, action: accept|decline|counter|cancel, slot?: epoch ms (counter)}"""
    uid = _signed_in_uid(req)
    data = req.data or {}
    try:
        return handle_respond(FirestoreStore(firestore.client()), uid, data.get("dateId"),
                              data.get("action"), data.get("slot"), _now())
    except MatchingError as e:
        raise _as_https_error(e) from e


@scheduler_fn.on_schedule(schedule="every 15 minutes", timezone=scheduler_fn.Timezone("Asia/Kolkata"))
def send_date_reminders(event: scheduler_fn.ScheduledEvent) -> None:
    db = firestore.client()
    handle_reminders(FirestoreStore(db), FcmNotifier(db), _now())


# ------------------------------------------------------------------ Phase 5

@https_fn.on_call()
def place_order(req: https_fn.CallableRequest) -> dict:
    """Request data: {dateId, items: [{itemId, qty}], note?}. Empty items cancels the surprise."""
    uid = _signed_in_uid(req)
    data = req.data or {}
    try:
        return handle_place_order(FirestoreStore(firestore.client()), uid, data.get("dateId"),
                                  data.get("items"), data.get("note"), _now())
    except MatchingError as e:
        raise _as_https_error(e) from e


# ------------------------------------------------------------------ Phase 6

@https_fn.on_call()
def confirm_met(req: https_fn.CallableRequest) -> dict:
    """Request data: {dateId, met: bool, feedback?: {venueRating 1-5, wouldGoAgain, note}}"""
    uid = _signed_in_uid(req)
    data = req.data or {}
    try:
        return handle_confirm_met(FirestoreStore(firestore.client()), uid, data.get("dateId"),
                                  data.get("met"), data.get("feedback"), _now())
    except MatchingError as e:
        raise _as_https_error(e) from e


# ------------------------------------------------------------------ Phase 7

@https_fn.on_call()
def generate_day_out(req: https_fn.CallableRequest) -> dict:
    """Request data: {pairId, inputs: {date: "YYYY-MM-DD", start: "HH:MM", end: "HH:MM",
    mood: chill|adventurous|foodie|artsy, budget: easy|comfy|splurge}}"""
    uid = _signed_in_uid(req)
    data = req.data or {}
    try:
        return handle_generate(FirestoreStore(firestore.client()), uid, data.get("pairId"), data.get("inputs"), _now())
    except MatchingError as e:
        raise _as_https_error(e) from e


@https_fn.on_call()
def book_day_out_stop(req: https_fn.CallableRequest) -> dict:
    """Request data: {pairId, stopId}"""
    uid = _signed_in_uid(req)
    data = req.data or {}
    try:
        return handle_book_stop(FirestoreStore(firestore.client()), uid, data.get("pairId"), data.get("stopId"), _now())
    except MatchingError as e:
        raise _as_https_error(e) from e


@firestore_fn.on_document_written(document="dayOuts/{pairId}")
def on_day_out_written(event: firestore_fn.Event[firestore_fn.Change[firestore_fn.DocumentSnapshot | None]]) -> None:
    db = firestore.client()
    before = event.data.before.to_dict() if event.data.before and event.data.before.exists else None
    after = event.data.after.to_dict() if event.data.after and event.data.after.exists else None
    handle_day_out_written(FirestoreStore(db), FcmNotifier(db), event.params["pairId"], before, after, _now())


# ------------------------------------------------------------------ Phase 9

def _call(req: https_fn.CallableRequest, fn):
    uid = _signed_in_uid(req)
    try:
        return fn(FirestoreStore(firestore.client()), uid, req.data or {})
    except MatchingError as e:
        raise _as_https_error(e) from e
    except BirthKeyMissing as e:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.FAILED_PRECONDITION, "Birth details are switched off right now.") from e


@https_fn.on_call(secrets=[BIRTH_DATA_KEY])
def save_birth(req: https_fn.CallableRequest) -> dict:
    """Request data: the BirthDetails map (year, month, day, hour, minute, timeUnknown, place)."""
    return _call(req, lambda store, uid, data: birth.handle_save_birth(store, uid, data, load_key()))


@https_fn.on_call(secrets=[BIRTH_DATA_KEY])
def get_my_birth(req: https_fn.CallableRequest) -> dict:
    return _call(req, lambda store, uid, data: birth.handle_get_my_birth(store, uid, load_key()))


@https_fn.on_call()
def delete_birth_data(req: https_fn.CallableRequest) -> dict:
    return _call(req, lambda store, uid, data: birth.handle_delete_birth(store, uid))


@https_fn.on_call()
def report_user(req: https_fn.CallableRequest) -> dict:
    """Request data: {targetUid, reason, details?, context?: {pairId, messageId, dateId, screen}, block?: bool}"""
    return _call(req, lambda store, uid, d: reports.handle_report(
        store, uid, d.get("targetUid"), d.get("reason"), d.get("details"), d.get("context"), d.get("block"), _now()))


@https_fn.on_call()
def block_user(req: https_fn.CallableRequest) -> dict:
    return _call(req, lambda store, uid, d: reports.handle_block(store, uid, d.get("targetUid"), _now()))


@https_fn.on_call()
def unblock_user(req: https_fn.CallableRequest) -> dict:
    return _call(req, lambda store, uid, d: reports.handle_unblock(store, uid, d.get("targetUid")))


@https_fn.on_call()
def start_verification(req: https_fn.CallableRequest) -> dict:
    return _call(req, lambda store, uid, d: verify.handle_start(store, uid, _now()))


@https_fn.on_call()
def submit_verification(req: https_fn.CallableRequest) -> dict:
    return _call(req, lambda store, uid, d: verify.handle_submit(store, uid, d.get("requestId"), _now()))


@https_fn.on_call(secrets=[BIRTH_DATA_KEY])
def export_my_data(req: https_fn.CallableRequest) -> dict:
    def run(store, uid, d):
        try:
            key = load_key()
        except BirthKeyMissing:
            key = None
        return account.handle_export(store, uid, key)

    return _call(req, run)


@https_fn.on_call(timeout_sec=300)
def delete_my_account(req: https_fn.CallableRequest) -> dict:
    """Request data: {confirm: "DELETE"}"""
    return _call(req, lambda store, uid, d: account.handle_delete_account(store, uid, d.get("confirm"), _now()))


# ---------------------------------------------------------------- Phase 10: beta
@https_fn.on_call()
def send_feedback(req: https_fn.CallableRequest) -> dict:
    """{text, kind: bug|idea|love|other, screen, appBuild, platform}"""
    return _call(req, lambda store, uid, d: feedback.handle_send_feedback(store, uid, d, _now()))


@https_fn.on_call()
def report_client_error(req: https_fn.CallableRequest) -> dict:
    """{message, stack, fatal, appBuild, platform}. Works signed out too."""
    uid = req.auth.uid if req.auth else None
    try:
        return feedback.handle_report_error(FirestoreStore(firestore.client()), uid, req.data or {}, _now())
    except MatchingError as e:
        raise _as_https_error(e) from e


# The Firebase CLI provides FIREBASE_CONFIG (with the default bucket) when deploying;
# outside it (unit tests) a placeholder keeps the module importable.
_PHOTO_BUCKET = None if os.environ.get("FIREBASE_CONFIG") else (os.environ.get("STORAGE_BUCKET") or "unit-tests.invalid")


@storage_fn.on_object_finalized(bucket=_PHOTO_BUCKET)
def on_photo_uploaded(event: storage_fn.CloudEvent[storage_fn.StorageObjectData]) -> None:
    obj = event.data
    if not (obj.name or "").startswith("users/") or "/photos/" not in (obj.name or ""):
        return
    handle_photo_uploaded(FirestoreStore(firestore.client()), CloudVision(), obj.bucket, obj.name, _now())
