from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from server.app.config import Settings  # noqa: E402
from server.app.db import (  # noqa: E402
    Base,
    ensure_schema,
    make_engine,
    make_session_factory,
)
from server.app.models import Book  # noqa: E402
from server.app.packs import (  # noqa: E402
    PackError,
    book_genres,
    validate_genres,
)


def backfill_genres(content_dir: Path, session: Session) -> int:
    """Fill empty genres from published manifests; idempotent."""
    updated = 0
    for book in session.scalars(select(Book)).all():
        if book_genres(book):
            continue
        manifest_path = Path(content_dir) / book.folder / "manifest.json"
        try:
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if not isinstance(manifest, dict):
            continue
        try:
            genres = validate_genres(manifest.get("genres"))
        except PackError:
            continue
        book.genres = json.dumps(genres, ensure_ascii=False)
        updated += 1
    if updated:
        session.commit()
    return updated


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Backfill book genres from published pack manifests."
    )
    parser.add_argument(
        "--content-dir",
        type=Path,
        help="Override STORYLINGO_CONTENT_DIR for the published packs.",
    )
    args = parser.parse_args(argv)

    settings = Settings.from_env(ROOT)
    content_dir = args.content_dir or settings.content_dir
    engine = make_engine(settings.database_url)
    Base.metadata.create_all(engine)
    ensure_schema(engine)
    factory = make_session_factory(engine)
    with factory() as session:
        updated = backfill_genres(content_dir, session)
    print(f"Genres backfilled for {updated} book(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())