from __future__ import annotations

import json
import logging
import os
from datetime import datetime, timezone
from typing import Any

from ..config import Settings

logger = logging.getLogger("storylingo.admin.rebuild")


def trigger_rebuild(settings: Settings, *, reason: str) -> bool:
    path = settings.site_rebuild_trigger
    if path is None:
        return False
    payload = {
        "requestedAt": datetime.now(timezone.utc)
        .isoformat()
        .replace("+00:00", "Z"),
        "reason": reason,
    }
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        temporary = path.with_name(f".{path.name}.tmp")
        temporary.write_text(
            json.dumps(payload, ensure_ascii=False), encoding="utf-8"
        )
        os.replace(temporary, path)
    except OSError as error:
        logger.warning("Site rebuild trigger failed: %s", error)
        return False
    logger.info("Site rebuild requested reason=%s", reason)
    return True


def read_rebuild_status(settings: Settings) -> dict[str, Any] | None:
    path = settings.site_rebuild_status
    if path is None:
        return None
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(payload, dict):
        return None
    return payload