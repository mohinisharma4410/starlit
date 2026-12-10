"""Chat side effects (Phase 3), triggered by Firestore writes.

  chats/{pairId}/messages/{id} created  -> update the pair's summary + unread count, push to the other person
  pairs/{pairId} created                -> push "It's a match" to the person who liked first

Pure logic over a Store + Notifier so it is unit-tested without Firebase.
Messages themselves are written by the app (security rules validate them).
"""
from __future__ import annotations

from typing import Optional, Protocol

PREVIEW_CHARS = 80


class Notifier(Protocol):
    def send(self, uid: str, title: str, body: str, data: dict[str, str]) -> int:
        """Push to all of `uid`'s devices. Returns how many devices it reached."""
        ...


def preview(text: str) -> str:
    text = " ".join((text or "").split())  # collapse newlines / runs of spaces
    return text if len(text) <= PREVIEW_CHARS else text[: PREVIEW_CHARS - 1].rstrip() + "…"


def handle_new_message(store, notifier: Notifier, pair_id: str, message: dict,
                       message_id: Optional[str] = None, now=None) -> Optional[str]:
    """Returns the recipient uid, or None if the message was ignored or hidden.

    Phase 9: text is checked (safety/moderation.py). Abuse is hidden from the
    recipient and reported; phone numbers, UPI ids, links and money talk get a
    safety tip on the recipient's side.
    """
    if message.get("seeded"):
        return None  # demo history written by tools/seed/seed_demo_accounts.py (it sets the summary itself)
    pair = store.get_pair(pair_id)
    sender = message.get("senderId")
    if not pair or sender not in pair.get("users", []) or pair.get("closed"):
        return None  # rules already block this; belt and braces
    recipient = next(u for u in pair["users"] if u != sender)
    if message.get("type", "text") == "text" and message_id:
        from safety.moderation import check_text
        from safety.reports import handle_system_report

        text = message.get("text", "")
        verdict = check_text(text)
        if verdict["action"] == "hide":
            # The text moves into the report (for reviewers) and out of the chat,
            # so the other person can't read it even outside the app.
            store.moderate_message(pair_id, message_id, {"hidden": True, "moderation": verdict, "text": ""})
            handle_system_report(store, sender, pair_id, message_id, verdict["reasons"], now,
                                 evidence=text)
            return None
        if verdict["action"] == "warn":
            store.moderate_message(pair_id, message_id, {"moderation": verdict})
    short = preview(message.get("text", ""))
    store.update_pair_after_message(pair_id, last_message=short, sender=sender, recipient=recipient)

    sender_name = ((pair.get("people") or {}).get(sender) or {}).get("name") or "Your match"
    notifier.send(recipient, sender_name, short, {"type": "message", "pairId": pair_id})
    return recipient


def handle_new_pair(notifier: Notifier, pair_id: str, pair: dict) -> Optional[str]:
    """The person whose like completed the match already sees 'It's a match' in
    the app, so only the person who liked first gets a push."""
    users = pair.get("users") or []
    completed_by = pair.get("completedBy")
    others = [u for u in users if u != completed_by]
    if len(users) != 2 or len(others) != 1:
        return None
    other = others[0]
    name = ((pair.get("people") or {}).get(completed_by) or {}).get("name") or "Someone"
    percent = pair.get("matchPercent")
    body = f"You and {name} both said yes" + (f" · {percent}% match" if percent is not None else "")
    notifier.send(other, "It's a match ✨", body, {"type": "match", "pairId": pair_id})
    return other


class FcmNotifier:
    """Sends with Firebase Cloud Messaging; tokens live in users/{uid}/private/fcm."""

    STALE = ("UnregisteredError", "SenderIdMismatchError")

    def __init__(self, db):
        self.db = db

    def send(self, uid, title, body, data):
        from firebase_admin import messaging
        from google.cloud.firestore_v1 import ArrayRemove

        ref = self.db.document(f"users/{uid}/private/fcm")
        snap = ref.get()
        tokens = list((snap.to_dict() or {}).get("tokens", [])) if snap.exists else []
        if not tokens:
            return 0
        msg = messaging.MulticastMessage(
            tokens=tokens,
            notification=messaging.Notification(title=title, body=body),
            data=data,
            android=messaging.AndroidConfig(
                priority="high",
                # tag: a newer message from the same chat replaces the older notification
                notification=messaging.AndroidNotification(tag=data.get("pairId")),
            ),
            apns=messaging.APNSConfig(
                payload=messaging.APNSPayload(aps=messaging.Aps(sound="default", thread_id=data.get("pairId")))
            ),
        )
        result = messaging.send_each_for_multicast(msg)
        stale = [
            tokens[i] for i, r in enumerate(result.responses)
            if not r.success and type(r.exception).__name__ in self.STALE
        ]
        if stale:
            ref.update({"tokens": ArrayRemove(stale)})
        return result.success_count
