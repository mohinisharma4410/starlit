"""First dates only at busy public places (and, once switched on, only at
Starlit partner venues, where the team can help if something goes wrong).

config/safety.firstDatePartnerOnly (bool, default false): set it to true once
there are enough partner venues in the city. Mirrored in the app's planner.
"""
from __future__ import annotations

from typing import Optional


def first_date_problem(venue: dict, config: Optional[dict]) -> Optional[str]:
    if venue.get("public") is False:
        return "First dates are at busy public places. Please pick a café or restaurant."
    if (config or {}).get("firstDatePartnerOnly") and not venue.get("partner"):
        return "First dates are at Starlit partner venues. Please pick one marked Partner."
    return None
