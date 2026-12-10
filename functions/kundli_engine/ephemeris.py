"""Birth details -> Moon profile + Manglik flag, using Swiss Ephemeris (Lahiri ayanamsa).

Runs server-side only (Cloud Function). The app never does astronomy.
Uses the built-in Moshier ephemeris (no data files needed); accuracy for the
Moon is well under an arc-second, far finer than a nakshatra pada (3deg20').
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from zoneinfo import ZoneInfo

import swisseph as swe

from .ashtakoota import MoonProfile

MANGLIK_HOUSES = (1, 2, 4, 7, 8, 12)
_FLAGS = swe.FLG_MOSEPH | swe.FLG_SIDEREAL


@dataclass(frozen=True)
class Kundli:
    moon: MoonProfile
    moon_longitude: float     # sidereal, degrees
    lagna_rashi: int          # 0..11 (meaningless if birth_time_approx)
    mars_rashi: int
    is_manglik: bool
    birth_time_approx: bool

    def to_dict(self) -> dict:
        return {
            "rashi": self.moon.rashi,
            "nakshatra": self.moon.nakshatra,
            "pada": self.moon.pada,
            "moonDegreeInSign": round(self.moon.degree_in_sign, 4),
            "moonLongitude": round(self.moon_longitude, 4),
            "lagnaRashi": self.lagna_rashi,
            "marsRashi": self.mars_rashi,
            "isManglik": self.is_manglik,
            "birthTimeApprox": self.birth_time_approx,
        }


def _julian_day_ut(local: datetime) -> float:
    ut = local.astimezone(ZoneInfo("UTC"))
    hour = ut.hour + ut.minute / 60.0 + ut.second / 3600.0
    return swe.julday(ut.year, ut.month, ut.day, hour, swe.GREG_CAL)


def compute_kundli(year: int, month: int, day: int, hour: int | None, minute: int | None,
                   tz: str, lat: float, lon: float) -> Kundli:
    """hour/minute = None means the user doesn't know their birth time -> noon."""
    approx = hour is None
    local = datetime(year, month, day, 12 if approx else hour, 0 if approx else (minute or 0),
                     tzinfo=ZoneInfo(tz))
    jd = _julian_day_ut(local)
    swe.set_sid_mode(swe.SIDM_LAHIRI)

    moon_lon = swe.calc_ut(jd, swe.MOON, _FLAGS)[0][0] % 360.0
    mars_lon = swe.calc_ut(jd, swe.MARS, _FLAGS)[0][0] % 360.0
    _, ascmc = swe.houses_ex(jd, lat, lon, b"W", swe.FLG_SIDEREAL)
    lagna_rashi = int((ascmc[0] % 360.0) // 30)

    moon = MoonProfile.from_longitude(moon_lon)
    mars_rashi = int(mars_lon // 30)

    def house_from(ref_rashi: int) -> int:
        return (mars_rashi - ref_rashi) % 12 + 1

    # Manglik from Moon always; from Lagna only when birth time is known.
    refs = [moon.rashi] + ([] if approx else [lagna_rashi])
    manglik = any(house_from(r) in MANGLIK_HOUSES for r in refs)

    return Kundli(moon=moon, moon_longitude=moon_lon, lagna_rashi=lagna_rashi,
                  mars_rashi=mars_rashi, is_manglik=manglik, birth_time_approx=approx)
