from __future__ import annotations

import re
from pathlib import Path
from typing import Annotated, Iterator

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import FileResponse
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from .config import Settings
from .models import MediaAsset

router = APIRouter(tags=["media"], include_in_schema=False)

SAFE_MEDIA_FILE_RE = re.compile(
    r"^[a-f0-9]{32}(?:-thumb)?\.(?:jpg|png|webp)$"
)
_MEDIA_TYPES = {".jpg": "image/jpeg", ".png": "image/png", ".webp": "image/webp"}


def get_session(request: Request) -> Iterator[Session]:
    session = request.app.state.session_factory()
    try:
        yield session
    finally:
        session.close()


def get_settings(request: Request) -> Settings:
    return request.app.state.settings


SessionDep = Annotated[Session, Depends(get_session)]
SettingsDep = Annotated[Settings, Depends(get_settings)]


@router.get("/media/{filename}")
def media_file(
    filename: str,
    settings: SettingsDep,
    session: SessionDep,
) -> FileResponse:
    if not SAFE_MEDIA_FILE_RE.fullmatch(filename):
        raise HTTPException(status_code=404, detail="Média introuvable.")
    asset = session.scalars(
        select(MediaAsset).where(
            MediaAsset.archived_at.is_(None),
            or_(
                MediaAsset.filename == filename,
                MediaAsset.thumb == filename,
            ),
        )
    ).first()
    if asset is None:
        raise HTTPException(status_code=404, detail="Média introuvable.")
    path = Path(settings.media_dir) / filename
    if not path.is_file():
        raise HTTPException(status_code=404, detail="Média introuvable.")
    suffix = path.suffix.lower()
    return FileResponse(
        path,
        media_type=_MEDIA_TYPES.get(suffix, "application/octet-stream"),
        headers={"Cache-Control": "public, max-age=86400"},
    )