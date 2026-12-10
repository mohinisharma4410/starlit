"""Places that aren't partners, for Day Out stops (Google Places API, New).

Text Search with a small field mask (id, name, address, location, rating,
type, Maps link) to keep the cost per call low, biased to around the pair.
Results are cached for a day. Without GOOGLE_PLACES_API_KEY the search says
it isn't set up rather than failing.
"""
from __future__ import annotations

import hashlib
from datetime import timedelta

import httpx

from ..db import utc
from ..errors import ApiError
from ..models import PlaceCache
from .context import Ctx

URL = "https://places.googleapis.com/v1/places:searchText"
FIELDS = ",".join([
    "places.id", "places.displayName", "places.formattedAddress", "places.location",
    "places.rating", "places.primaryType", "places.googleMapsUri",
])
CACHE_FOR = timedelta(hours=24)
MAX_RESULTS = 8


def _key(query: str, lat: float | None, lon: float | None) -> str:
    where = f"{round(lat, 2)},{round(lon, 2)}" if lat is not None and lon is not None else "-"
    return hashlib.sha256(f"{query.strip().lower()}|{where}".encode()).hexdigest()


def _normalise(place: dict) -> dict:
    loc = place.get("location") or {}
    return {
        "placeId": place.get("id"),
        "name": (place.get("displayName") or {}).get("text") or "",
        "address": place.get("formattedAddress") or "",
        "lat": loc.get("latitude"),
        "lon": loc.get("longitude"),
        "rating": place.get("rating"),
        "type": place.get("primaryType") or "",
        "mapsUrl": place.get("googleMapsUri") or "",
    }


def search(ctx: Ctx, query: str, lat: float | None, lon: float | None,
           client: httpx.Client | None = None) -> list[dict]:
    q = (query or "").strip()
    if len(q) < 2:
        raise ApiError(400, "too-short", "Type at least 2 letters.")
    key = _key(q, lat, lon)
    hit = ctx.s.get(PlaceCache, key)
    if hit and utc(hit.fetched_at) > ctx.now - CACHE_FOR:
        return hit.payload
    if not ctx.settings.google_places_key:
        raise ApiError(503, "not-set-up", "Searching for any place isn't set up yet.")
    body: dict = {"textQuery": q[:120], "maxResultCount": MAX_RESULTS, "languageCode": "en"}
    if lat is not None and lon is not None:
        body["locationBias"] = {"circle": {"center": {"latitude": lat, "longitude": lon}, "radius": 15000.0}}
    http = client or httpx.Client(timeout=10)
    try:
        r = http.post(URL, json=body, headers={"X-Goog-Api-Key": ctx.settings.google_places_key,
                                               "X-Goog-FieldMask": FIELDS})
        r.raise_for_status()
    except httpx.HTTPError as e:
        raise ApiError(502, "places-failed", "Place search isn't working right now. Try again soon.") from e
    results = [_normalise(p) for p in (r.json().get("places") or []) if (p.get("location") or {}).get("latitude")]
    if hit:
        hit.payload, hit.fetched_at = results, ctx.now
    else:
        ctx.s.add(PlaceCache(key=key, payload=results, fetched_at=ctx.now))
    return results
