"""Report and block.

Blocking is mutual and immediate: neither person sees the other in the feed
again, the chat closes (the rules refuse new messages), upcoming dates are
cancelled (tables released, surprises refunded), and the other person isn't
told why. Reporting files a report for the Starlit team and, unless the
reporter says otherwise, blocks too. Three different people reporting someone
within 30 days pauses that profile until the team has looked.
"""
from __future__ import annotations

from datetime import timedelta

from matching.feed import MatchingError, pair_id

REASONS = {
    "fake_profile": "Fake profile or catfishing",
    "inappropriate_photos": "Inappropriate photos",
    "harassment": "Harassment or hateful messages",
    "scam": "Asking for money or a scam",
    "underage": "Seems to be under 18",
    "date_behaviour": "Behaviour on a date",
    "other": "Something else",
}
URGENT = {"underage", "date_behaviour"}
MAX_REPORTS_PER_DAY = 20
AUTO_PAUSE_REPORTERS = 3
AUTO_PAUSE_WINDOW = timedelta(days=30)


def _other_ok(store, uid: str, target) -> str:
    if not isinstance(target, str) or not target or target == uid or not store.get_profile(target):
        raise MatchingError("not-found", "That person isn't on Starlit any more.")
    return target


def close_pair(store, uid: str, other: str, now) -> None:
    """End the match: close the chat and cancel what's coming up."""
    from partners_link import notify_date_cancelled
    from shop.gifts import on_date_cancelled

    pid = pair_id(uid, other)
    if not store.get_pair(pid):
        return
    store.close_pair(pid, uid, now)
    for date_id, d in store.active_dates(pid, now):
        store.update_date(date_id, {"status": "cancelled", "cancelledBy": uid}, {
            "senderId": uid, "type": "date_update", "text": "This date was cancelled."})
        on_date_cancelled(store, d, date_id)
        notify_date_cancelled(date_id)


def handle_block(store, uid: str, target, now) -> dict:
    target = _other_ok(store, uid, target)
    store.block(uid, target, now)
    close_pair(store, uid, target, now)
    return {"ok": True}


def handle_unblock(store, uid: str, target) -> dict:
    """They can show up in each other's feed again. The old chat stays closed."""
    if not isinstance(target, str) or not target:
        raise MatchingError("invalid-argument", "Who should be unblocked?")
    store.unblock(uid, target)
    return {"ok": True}


def handle_report(store, uid: str, target, reason, details, context, block, now) -> dict:
    target = _other_ok(store, uid, target)
    if reason not in REASONS:
        raise MatchingError("invalid-argument", "Pick what happened.")
    details = (details or "").strip() if isinstance(details, str) else ""
    if len(details) > 1000:
        raise MatchingError("invalid-argument", "Please keep it under 1000 characters.")
    if store.reports_by(uid, now - timedelta(days=1)) >= MAX_REPORTS_PER_DAY:
        raise MatchingError("failed-precondition", "You've sent a lot of reports today. Our team will get to them.")
    ctx = context if isinstance(context, dict) else {}
    ctx = {k: str(ctx[k])[:80] for k in ("pairId", "messageId", "dateId", "screen") if ctx.get(k)}
    report_id = store.add_report({
        "reporter": uid, "target": target, "reason": reason, "details": details, "context": ctx,
        "priority": "urgent" if reason in URGENT else "normal", "status": "open", "createdAt": now,
    })
    if block is not False:
        handle_block(store, uid, target, now)
    reporters = {r["reporter"] for r in store.reports_against(target, now - AUTO_PAUSE_WINDOW)}
    if len(reporters) >= AUTO_PAUSE_REPORTERS or reason == "underage":
        store.suspend_user(target, f"auto: {len(reporters)} reports" if reason != "underage" else "auto: underage report", now)
    return {"ok": True, "reportId": report_id}


def handle_system_report(store, sender: str, pair_id_: str, message_id: str, reasons: list[str], now,
                         evidence: str = "") -> None:
    """Hidden chat messages open a report by themselves (no block)."""
    store.add_report({
        "reporter": "system", "target": sender, "reason": "harassment",
        "details": f"Message hidden automatically ({', '.join(reasons)}): {evidence[:1000]}",
        "context": {"pairId": pair_id_, "messageId": message_id}, "priority": "normal", "status": "open",
        "createdAt": now,
    })
