from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime
from typing import Callable

from sqlalchemy.orm import Session

from ..config import Settings
from .bridge import Bridge
from .providers import PaymentProvider


@dataclass
class Ctx:
    """Everything a service call needs: the DB session, payment provider, Firestore bridge, settings and "now"."""
    s: Session
    provider: PaymentProvider
    bridge: Bridge
    settings: Settings
    now: datetime
    after: list[Callable[[], None]] = field(default_factory=list)

    def later(self, fn: Callable[[], None]) -> None:
        """Run `fn` once the database change is saved (Firestore writes, so they never get ahead of it)."""
        self.after.append(fn)

    def commit(self) -> None:
        self.s.commit()
        pending, self.after = self.after, []
        for fn in pending:
            fn()
