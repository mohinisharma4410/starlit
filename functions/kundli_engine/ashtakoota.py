"""Ashtakoota (Guna Milan) scoring: pure table lookups, no astronomy.

Input is each person's Moon profile (computed once at signup by ephemeris.py).
Mirrored in Dart: lib/features/kundli/domain/ashtakoota.dart
"""
from __future__ import annotations

from dataclasses import dataclass, asdict
from typing import List, Optional

from . import tables as t


@dataclass(frozen=True)
class MoonProfile:
    rashi: int             # 0..11
    nakshatra: int         # 0..26
    pada: int              # 1..4
    degree_in_sign: float  # 0..30, sidereal (needed for Dhanu/Makara Vashya split)

    @staticmethod
    def from_longitude(sidereal_moon_longitude: float) -> "MoonProfile":
        lon = sidereal_moon_longitude % 360.0
        # One pada = 3deg20' = 1/108 of the zodiac; 9 padas = 1 rashi exactly.
        # Deriving rashi, nakshatra and pada from the same integer keeps them consistent at boundaries.
        pada_index = min(int(lon * 108.0 / 360.0), 107)
        return MoonProfile(rashi=pada_index // 9, nakshatra=pada_index // 4, pada=pada_index % 4 + 1,
                           degree_in_sign=lon - (pada_index // 9) * 30.0)


@dataclass(frozen=True)
class KootaScore:
    key: str      # varna, vashya, tara, yoni, maitri, gana, bhakoot, nadi
    score: float
    max: float


@dataclass(frozen=True)
class AshtakootaResult:
    total: float
    kootas: List[KootaScore]

    def to_dict(self) -> dict:
        return {"total": self.total, "kootas": [asdict(k) for k in self.kootas]}


def _count(from_idx: int, to_idx: int, n: int) -> int:
    """Inclusive count from one index to another (1..n)."""
    return (to_idx - from_idx) % n + 1


def varna(groom: MoonProfile, bride: MoonProfile) -> float:
    return 1.0 if t.VARNA_RANK_BY_RASHI[groom.rashi] >= t.VARNA_RANK_BY_RASHI[bride.rashi] else 0.0


def vashya(groom: MoonProfile, bride: MoonProfile) -> float:
    g = t.vashya_group(groom.rashi, groom.degree_in_sign)
    b = t.vashya_group(bride.rashi, bride.degree_in_sign)
    return t.VASHYA_TABLE[b][g]


def tara(groom: MoonProfile, bride: MoonProfile) -> float:
    score = 0.0
    for a, b in ((bride.nakshatra, groom.nakshatra), (groom.nakshatra, bride.nakshatra)):
        if _count(a, b, 27) % 9 not in t.TARA_BAD_REMAINDERS:
            score += 1.5
    return score


def yoni(groom: MoonProfile, bride: MoonProfile) -> float:
    return float(t.YONI_TABLE[t.YONI_BY_NAKSHATRA[groom.nakshatra]][t.YONI_BY_NAKSHATRA[bride.nakshatra]])


def maitri(groom: MoonProfile, bride: MoonProfile) -> float:
    lg, lb = t.RASHI_LORD[groom.rashi], t.RASHI_LORD[bride.rashi]
    if lg == lb:
        return 5.0
    return t.MAITRI_POINTS[frozenset([t.FRIENDSHIP[lg][lb], t.FRIENDSHIP[lb][lg]])]


def gana(groom: MoonProfile, bride: MoonProfile) -> float:
    return float(t.GANA_TABLE[t.GANA_BY_NAKSHATRA[bride.nakshatra]][t.GANA_BY_NAKSHATRA[groom.nakshatra]])


def bhakoot(groom: MoonProfile, bride: MoonProfile) -> float:
    return 0.0 if _count(bride.rashi, groom.rashi, 12) in t.BHAKOOT_BAD else 7.0


def nadi(groom: MoonProfile, bride: MoonProfile) -> float:
    return 0.0 if t.NADI_BY_NAKSHATRA[groom.nakshatra] == t.NADI_BY_NAKSHATRA[bride.nakshatra] else 8.0


KOOTAS = (
    ("varna", varna, 1.0), ("vashya", vashya, 2.0), ("tara", tara, 3.0),
    ("yoni", yoni, 4.0), ("maitri", maitri, 5.0), ("gana", gana, 6.0),
    ("bhakoot", bhakoot, 7.0), ("nadi", nadi, 8.0),
)


def ashtakoota(groom: MoonProfile, bride: MoonProfile) -> AshtakootaResult:
    """Traditional orientation: groom vs bride."""
    kootas = [KootaScore(k, fn(groom, bride), mx) for k, fn, mx in KOOTAS]
    return AshtakootaResult(total=sum(k.score for k in kootas), kootas=kootas)


def match(a: MoonProfile, b: MoonProfile,
          a_gender: Optional[str] = None, b_gender: Optional[str] = None) -> AshtakootaResult:
    """Score any pair of app users.

    Ashtakoota is defined for a groom and a bride, and three kootas (Varna,
    Vashya, Gana) are direction-sensitive. For a
    man + woman we use the traditional orientation. For every other pairing
    we average both orientations so neither person is arbitrarily "the groom".
    """
    if a_gender == "man" and b_gender == "woman":
        return ashtakoota(a, b)
    if a_gender == "woman" and b_gender == "man":
        return ashtakoota(b, a)
    r1, r2 = ashtakoota(a, b), ashtakoota(b, a)
    kootas = [KootaScore(k1.key, (k1.score + k2.score) / 2.0, k1.max) for k1, k2 in zip(r1.kootas, r2.kootas)]
    return AshtakootaResult(total=sum(k.score for k in kootas), kootas=kootas)
