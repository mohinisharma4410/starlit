"""Photo verification: a selfie copying a random pose, checked by a person.

start_verification   -> a pose and an id; the app takes the selfie and uploads it
                        to verifications/{uid}/{id}.jpg (owner can create, nobody can read)
submit_verification  -> queued for review (admin panel → Trust & safety)
review (admin)       -> approved: users/{uid}.verified = true (and on their matches)
"""
from __future__ import annotations

import secrets
from datetime import timedelta

from matching.feed import MatchingError

POSES = [
    "Hold up two fingers like a peace sign ✌️",
    "Give a thumbs up 👍",
    "Touch your nose with one finger",
    "Put your hand on your cheek",
    "Wave with your hand open 👋",
    "Make an OK sign with your fingers 👌",
]
RETRY_AFTER = timedelta(hours=1)


def handle_start(store, uid: str, now, rng=secrets) -> dict:
    current = store.get_verification(uid) or {}
    if current.get("status") == "approved":
        return {"status": "approved"}
    if current.get("status") == "pending":
        raise MatchingError("failed-precondition", "Your selfie is being checked. It usually takes less than a day.")
    if current.get("status") == "rejected" and current.get("reviewedAt") and now - current["reviewedAt"] < RETRY_AFTER:
        raise MatchingError("failed-precondition", "You can try again in an hour.")
    request_id = secrets.token_hex(8)
    pose = POSES[rng.randbelow(len(POSES))]
    store.set_verification(uid, {"status": "started", "requestId": request_id, "pose": pose, "startedAt": now})
    return {"status": "started", "requestId": request_id, "pose": pose,
            "uploadPath": f"verifications/{uid}/{request_id}.jpg"}


def handle_submit(store, uid: str, request_id, now) -> dict:
    current = store.get_verification(uid) or {}
    if current.get("status") != "started" or current.get("requestId") != request_id:
        raise MatchingError("failed-precondition", "Start again: that selfie request has expired.")
    if not store.file_exists(f"verifications/{uid}/{request_id}.jpg"):
        raise MatchingError("failed-precondition", "The selfie didn't upload. Please try again.")
    store.set_verification(uid, {**current, "status": "pending", "submittedAt": now})
    return {"status": "pending"}


def handle_review(store, uid: str, approve: bool, reason: str, reviewer: str, now) -> None:
    """For the admin panel."""
    current = store.get_verification(uid) or {}
    if current.get("status") != "pending":
        raise MatchingError("failed-precondition", "That selfie isn't waiting for review.")
    store.set_verification(uid, {**current, "status": "approved" if approve else "rejected",
                                 "reviewedAt": now, "reviewer": reviewer, "reason": "" if approve else reason[:200]})
    store.set_verified(uid, approve)
    store.delete_files(f"verifications/{uid}/")  # the selfie is only kept until it's checked
    store.add_notice(uid, {"kind": "verification", "at": now, "text": (
        "You're verified ✓ Your badge now shows on your profile." if approve else
        f"We couldn't verify your selfie{': ' + reason if reason else ''}. You can try again in an hour.")})
