"""Birth details: saved encrypted by the server, readable only by their owner."""
from __future__ import annotations

from matching.feed import MatchingError

from .crypto import seal, unseal


def _int(data: dict, key: str, lo: int, hi: int, optional: bool = False):
    v = data.get(key)
    if v is None and optional:
        return None
    if isinstance(v, bool) or not isinstance(v, int) or not lo <= v <= hi:
        raise MatchingError("invalid-argument", "Please check your birth details.")
    return v


def clean_birth(data) -> dict:
    """Only the fields the app sends (BirthDetails.toMap), checked."""
    if not isinstance(data, dict):
        raise MatchingError("invalid-argument", "Please check your birth details.")
    out = {"year": _int(data, "year", 1900, 2100), "month": _int(data, "month", 1, 12), "day": _int(data, "day", 1, 31),
           "hour": _int(data, "hour", 0, 23, optional=True), "minute": _int(data, "minute", 0, 59, optional=True),
           "timeUnknown": bool(data.get("timeUnknown"))}
    place = data.get("place")
    if place is not None:
        if not isinstance(place, dict):
            raise MatchingError("invalid-argument", "Please check your birth place.")
        allowed = ("name", "region", "countryCode", "lat", "lon", "tz")
        out["place"] = {k: place.get(k) for k in allowed if k in place}
        if len(str(out["place"].get("name", ""))) > 120:
            raise MatchingError("invalid-argument", "Please check your birth place.")
    return out


def handle_save_birth(store, uid: str, data, key: bytes) -> dict:
    birth = clean_birth(data)
    store.set_birth_doc(uid, seal(birth, key, uid))
    return {"ok": True}


def handle_get_my_birth(store, uid: str, key: bytes) -> dict:
    doc = store.get_birth_doc(uid)
    return {"birth": unseal(doc, key, uid) if doc else None}


def handle_delete_birth(store, uid: str) -> dict:
    """Withdraw consent for birth data: birth, kundli and stars go; matching pauses."""
    store.delete_birth_data(uid)
    return {"ok": True}
