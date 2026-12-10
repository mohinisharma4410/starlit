"""Photo checks with Cloud Vision SafeSearch, on every profile photo upload.

Removed (photo deleted, taken off the profile, owner told why) when Vision
says adult or violent content is LIKELY or VERY_LIKELY, or "racy" is
VERY_LIKELY. Everything else stays. Needs the Cloud Vision API enabled on the
project; without it, photos are left alone and the error is logged.
"""
from __future__ import annotations

import logging
import re
from typing import Protocol

log = logging.getLogger(__name__)

LEVELS = ["UNKNOWN", "VERY_UNLIKELY", "UNLIKELY", "POSSIBLE", "LIKELY", "VERY_LIKELY"]
PATH = re.compile(r"^users/([^/]+)/photos/[^/]+$")


class Vision(Protocol):
    def safe_search(self, gcs_uri: str) -> dict: ...


class CloudVision:
    """Vision REST API with the function's own service account (no extra package)."""
    URL = "https://vision.googleapis.com/v1/images:annotate"

    def safe_search(self, gcs_uri):
        import google.auth
        from google.auth.transport.requests import AuthorizedSession

        creds, _ = google.auth.default(scopes=["https://www.googleapis.com/auth/cloud-vision"])
        r = AuthorizedSession(creds).post(self.URL, json={"requests": [{
            "image": {"source": {"gcsImageUri": gcs_uri}}, "features": [{"type": "SAFE_SEARCH_DETECTION"}]}]},
            timeout=20)
        r.raise_for_status()
        return (r.json().get("responses") or [{}])[0].get("safeSearchAnnotation") or {}


def _at_least(value: str | None, level: str) -> bool:
    return LEVELS.index(value or "UNKNOWN") >= LEVELS.index(level) if (value or "UNKNOWN") in LEVELS else False


def verdict(annotation: dict) -> list[str]:
    """Why a photo should go (empty = fine)."""
    out = []
    if _at_least(annotation.get("adult"), "LIKELY"):
        out.append("nudity")
    if _at_least(annotation.get("violence"), "LIKELY"):
        out.append("violence")
    if _at_least(annotation.get("racy"), "VERY_LIKELY"):
        out.append("too revealing")
    return out


def handle_photo_uploaded(store, vision: Vision, bucket: str, path: str, now) -> list[str]:
    m = PATH.match(path or "")
    if not m:
        return []
    uid = m.group(1)
    try:
        reasons = verdict(vision.safe_search(f"gs://{bucket}/{path}"))
    except Exception as e:  # API off, quota... don't block uploads
        log.warning("SafeSearch failed for %s: %s", path, e)
        return []
    if reasons:
        store.remove_photo(uid, bucket, path)
        store.add_notice(uid, {"kind": "photo_removed", "reasons": reasons, "at": now,
                               "text": "We removed one of your photos because it didn't follow our community "
                                       "guidelines (" + ", ".join(reasons) + ")."})
    return reasons
