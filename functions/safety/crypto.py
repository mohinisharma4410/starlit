"""Birth details encrypted at rest (AES-256-GCM).

The key lives in Secret Manager as BIRTH_DATA_KEY (32 random bytes, base64):

    python -c "import os,base64;print(base64.urlsafe_b64encode(os.urandom(32)).decode())"
    firebase functions:secrets:set BIRTH_DATA_KEY

users/{uid}/private/birth then holds only:
    {v: 1, kid, nonce, ct, bdayTag}
`bdayTag` is a keyed hash of "MM-DD" so the daily age update can find today's
birthdays without the date itself being readable. Nobody reads this doc from
the app; the owner gets their details back through get_my_birth.
"""
from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

VERSION = 1


class BirthKeyMissing(RuntimeError):
    pass


def load_key(raw: str | None = None) -> bytes:
    raw = raw if raw is not None else os.environ.get("BIRTH_DATA_KEY", "")
    if not raw:
        raise BirthKeyMissing("BIRTH_DATA_KEY isn't set (firebase functions:secrets:set BIRTH_DATA_KEY)")
    key = base64.urlsafe_b64decode(raw + "=" * (-len(raw) % 4))
    if len(key) != 32:
        raise BirthKeyMissing("BIRTH_DATA_KEY must be 32 bytes, base64")
    return key


def key_id(key: bytes) -> str:
    return hashlib.sha256(b"starlit-kid" + key).hexdigest()[:8]


def _b64(b: bytes) -> str:
    return base64.urlsafe_b64encode(b).decode().rstrip("=")


def _unb64(s: str) -> bytes:
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def birthday_tag(month: int, day: int, key: bytes) -> str:
    return hmac.new(key, f"bday:{month:02d}-{day:02d}".encode(), hashlib.sha256).hexdigest()[:24]


def seal(birth: dict, key: bytes, uid: str) -> dict:
    """Encrypt `birth` for `uid` (the uid is bound in, so a doc can't be copied to another user)."""
    nonce = os.urandom(12)
    ct = AESGCM(key).encrypt(nonce, json.dumps(birth, sort_keys=True).encode(), uid.encode())
    return {"v": VERSION, "kid": key_id(key), "nonce": _b64(nonce), "ct": _b64(ct),
            "bdayTag": birthday_tag(int(birth["month"]), int(birth["day"]), key)}


def is_sealed(doc: dict | None) -> bool:
    return bool(doc) and doc.get("v") == VERSION and "ct" in doc


def unseal(doc: dict, key: bytes, uid: str) -> dict:
    """The birth details; also reads the old plain-text docs (before Phase 9)."""
    if not is_sealed(doc):
        return {k: v for k, v in (doc or {}).items() if k not in ("updatedAt",)}
    return json.loads(AESGCM(key).decrypt(_unb64(doc["nonce"]), _unb64(doc["ct"]), uid.encode()))
