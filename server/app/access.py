from __future__ import annotations

import time

from .models import Subscription

ACTIVE_STATUSES = frozenset({"active", "grace", "cancelled"})


def now_ms() -> int:
    return int(time.time() * 1000)


def is_subscription_active(
    row: Subscription | None, at_ms: int | None = None
) -> bool:
    if row is None or row.status not in ACTIVE_STATUSES:
        return False
    expires_at_ms = row.expires_at_ms
    return expires_at_ms is None or expires_at_ms > (at_ms or now_ms())