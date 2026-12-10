"""Flowers & chocolates (Phase 5): personalised picks and surprise orders.

Picks are mirrored in Dart (lib/features/shop/domain/gift_picks.dart) and
checked against shared fixtures (tools/shop/generate_fixtures.py).

A surprise order belongs to the BUYER only: users/{buyer}/orders/{dateId}.
The recipient never sees it before the date.
"""
from __future__ import annotations

from datetime import datetime, timedelta
from typing import Optional

from matching.feed import MatchingError

CUTOFF = timedelta(hours=3)   # florists need time to prepare and deliver
MAX_QTY_EACH = 3
MAX_QTY_TOTAL = 6
MAX_NOTE = 120
ACTIVE_DATE = ("proposed", "accepted")

# Diets that rule out egg; vegan rules out anything not marked vegan.
NO_EGG_DIETS = ("veg", "jain", "vegan")


def is_safe_for(item: dict, recipient: dict) -> bool:
    """Chocolates only: never suggest or sell something the recipient can't eat."""
    if item.get("type") != "chocolate":
        return True
    contains = set(item.get("contains") or [])
    if contains & set(recipient.get("allergies") or []):
        return False
    diet = recipient.get("diet")
    if diet == "vegan" and not item.get("vegan"):
        return False
    if diet in NO_EGG_DIETS and "egg" in contains:
        return False
    return True


def pick_gifts(items: list[dict], recipient: dict) -> dict:
    """recipient: {"flowers": [...], "chocolates": [...], "allergies": [...], "diet": str|None}

    Returns {"flowers": [ids], "chocolates": [ids], "flowersNote": str|None,
             "chocolatesNote": str|None, "matched": {id: [tags]}}.
    Favourites come first, then cheaper first. "none" means "not my thing":
    nothing of that kind is suggested.
    """
    out = {"flowers": [], "chocolates": [], "flowersNote": None, "chocolatesNote": None, "matched": {}}
    for kind, key in (("flower", "flowers"), ("chocolate", "chocolates")):
        likes = list(recipient.get(key) or [])
        if "none" in likes:
            out[f"{key}Note"] = "not_into"
            continue
        ranked = []
        for it in items:
            if it.get("type") != kind or not is_safe_for(it, recipient):
                continue
            matched = [t for t in it.get("tags") or [] if t in likes]
            if matched:
                out["matched"][it["id"]] = matched
            score = 2 if matched else (1 if kind == "flower" and "mixed" in (it.get("tags") or []) else 0)
            ranked.append((-score, it["price"], it["name"], it["id"]))
        ranked.sort()
        out[key] = [r[3] for r in ranked]
        if not likes:
            out[f"{key}Note"] = "no_favourites"
    return out


def recipient_of(profile: Optional[dict]) -> dict:
    p = profile or {}
    return {
        "flowers": (p.get("littleThings") or {}).get("flowers") or [],
        "chocolates": (p.get("littleThings") or {}).get("chocolates") or [],
        "allergies": (p.get("foodPrefs") or {}).get("allergies") or [],
        "diet": (p.get("foodPrefs") or {}).get("diet"),
    }


# ------------------------------------------------------------------ orders
def handle_place_order(store, uid: str, date_id: str, items, note, now: datetime) -> dict:
    """Place or replace the caller's surprise for a date. Empty items cancels it."""
    d = store.get_date(date_id) if isinstance(date_id, str) and date_id else None
    if not d or uid not in (d.get("users") or []):
        raise MatchingError("not-found", "That date isn't available.")
    if d.get("status") not in ACTIVE_DATE or d["slot"] <= now:
        raise MatchingError("failed-precondition", "This date isn't coming up any more.")
    existing = store.get_order(uid, date_id) or {}
    if (existing.get("payment") or {}).get("status") == "paid":
        raise MatchingError("failed-precondition", "This surprise is already paid for, so it can't be changed.")

    if not items:
        store.set_order(uid, date_id, {"status": "cancelled", "items": [], "total": 0})
        return {"status": "cancelled", "total": 0}

    if d["slot"] - now < CUTOFF:
        raise MatchingError("failed-precondition",
                            "It's too close to the date to arrange this. Surprises need 3 hours.")
    if not isinstance(items, list) or not all(isinstance(i, dict) for i in items):
        raise MatchingError("invalid-argument", "Invalid items.")
    wanted: dict[str, int] = {}
    for line in items:
        item_id, qty = line.get("itemId"), line.get("qty")
        if not isinstance(item_id, str) or isinstance(qty, bool) or not isinstance(qty, int):
            raise MatchingError("invalid-argument", "Invalid items.")
        if not 1 <= qty <= MAX_QTY_EACH or item_id in wanted:
            raise MatchingError("invalid-argument", f"Up to {MAX_QTY_EACH} of each item.")
        wanted[item_id] = qty
    if sum(wanted.values()) > MAX_QTY_TOTAL:
        raise MatchingError("invalid-argument", f"Up to {MAX_QTY_TOTAL} items per surprise.")
    if note is not None and (not isinstance(note, str) or len(note) > MAX_NOTE):
        raise MatchingError("invalid-argument", f"Card message can be up to {MAX_NOTE} characters.")

    catalogue = store.get_shop_items(list(wanted))
    missing = [i for i in wanted if i not in catalogue]
    if missing:
        raise MatchingError("not-found", "Some items aren't available any more.")

    recipient_uid = next(u for u in d["users"] if u != uid)
    recipient = recipient_of(store.get_profile(recipient_uid))
    their_name = ((d.get("people") or {}).get(recipient_uid) or {}).get("name") or "Your match"
    for item_id in wanted:
        if not is_safe_for(catalogue[item_id], recipient):
            raise MatchingError("invalid-argument",
                                f"{catalogue[item_id]['name']} isn't suitable for {their_name}'s diet or allergies.")

    lines = []
    for item_id, qty in wanted.items():
        it = catalogue[item_id]  # prices always come from the catalogue, never the app
        lines.append({"itemId": item_id, "name": it["name"], "type": it["type"], "price": it["price"],
                      "qty": qty, "lineTotal": it["price"] * qty})
    total = sum(line["lineTotal"] for line in lines)
    order = {
        "buyer": uid,
        "recipient": recipient_uid,
        "dateId": date_id,
        "pairId": d["pairId"],
        "items": lines,
        "total": total,
        "note": (note or "").strip(),
        "deliverTo": d.get("venue") or {},
        "deliverAt": d["slot"],
        "status": "placed",
        "sample": True,
    }
    store.set_order(uid, date_id, order)
    return {"status": "placed", "total": total}


def on_date_cancelled(store, date: dict, date_id: str) -> None:
    """Date cancelled or declined: both people's surprises are cancelled."""
    for uid in date.get("users") or []:
        store.update_order_if_exists(uid, date_id, {"status": "cancelled"})


def on_date_moved(store, date: dict, date_id: str, new_slot: datetime) -> None:
    """New time at the same place: surprises follow the date."""
    for uid in date.get("users") or []:
        store.update_order_if_exists(uid, date_id, {"deliverAt": new_slot})
