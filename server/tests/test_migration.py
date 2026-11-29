from __future__ import annotations

import json
from pathlib import Path

from fastapi.testclient import TestClient
from sqlalchemy import inspect, text

from server.app.config import Settings
from server.app.db import Base, ensure_schema, make_engine
from server.app.main import create_app
from server.app.models import Book
from server.app.packs import book_genres, publish_pack
from server.scripts.backfill_genres import backfill_genres

LEGACY_DDL = """
CREATE TABLE books (
    id VARCHAR(120) NOT NULL PRIMARY KEY,
    title VARCHAR(300) NOT NULL,
    title_fr VARCHAR(300) NOT NULL,
    author VARCHAR(200) NOT NULL,
    level VARCHAR(8) NOT NULL,
    description_fr VARCHAR(1000) NOT NULL,
    pack_version VARCHAR(20) NOT NULL,
    chapter_count INTEGER NOT NULL,
    total_minutes INTEGER NOT NULL,
    new_word_count INTEGER NOT NULL,
    folder VARCHAR(120) NOT NULL,
    is_free BOOLEAN NOT NULL,
    updated_at DATETIME NOT NULL
)
"""

LEGACY_INSERT = """
INSERT INTO books (
    id, title, title_fr, author, level, description_fr, pack_version,
    chapter_count, total_minutes, new_word_count, folder, is_free, updated_at
) VALUES (
    'demo-book', 'Demo Book', 'Livre', 'Storylingo', 'a2', 'Desc', '1.0.0',
    1, 2, 1, 'demo-book', 1, '2026-01-01 00:00:00'
)
"""


def _legacy_database(tmp_path: Path) -> str:
    database = tmp_path / "legacy.db"
    engine = make_engine(f"sqlite:///{database.as_posix()}")
    with engine.begin() as connection:
        connection.execute(text(LEGACY_DDL))
        connection.execute(text(LEGACY_INSERT))
    engine.dispose()
    return f"sqlite:///{database.as_posix()}"


def _columns(database_url: str) -> set[str]:
    engine = make_engine(database_url)
    columns = {column["name"] for column in inspect(engine).get_columns("books")}
    engine.dispose()
    return columns


def _column_type(database_url: str, name: str) -> str:
    engine = make_engine(database_url)
    column = next(
        column
        for column in inspect(engine).get_columns("books")
        if column["name"] == name
    )
    engine.dispose()
    return str(column["type"]).upper()


def test_ensure_schema_adds_genres_and_backfills_default(tmp_path: Path) -> None:
    database_url = _legacy_database(tmp_path)
    assert "genres" not in _columns(database_url)

    engine = make_engine(database_url)
    ensure_schema(engine)
    ensure_schema(engine)

    with engine.connect() as connection:
        value = connection.execute(
            text("SELECT genres FROM books WHERE id = 'demo-book'")
        ).scalar_one()
    engine.dispose()

    assert "genres" in _columns(database_url)
    assert _column_type(database_url, "genres") == "TEXT"
    assert value == "[]"


def test_genres_accepts_payloads_longer_than_a_short_varchar(
    app, settings: Settings, make_pack
) -> None:
    genres = [f"genre-{index:03d}" for index in range(30)]
    source = make_pack("wide-genres", manifest_overrides={"genres": ["mystery"]})
    with app.state.session_factory() as session:
        book = publish_pack(source, settings.content_dir, session)
        book.genres = json.dumps(genres)
        session.commit()

    with app.state.session_factory() as session:
        stored = session.get(Book, "demo-book")
        assert stored is not None
        assert len(stored.genres) > 200
        assert book_genres(stored) == genres


def test_create_app_migrates_a_legacy_database(tmp_path: Path) -> None:
    database_url = _legacy_database(tmp_path)
    settings = Settings(
        database_url=database_url,
        content_dir=tmp_path / "packs",
        public_base_url=None,
    )
    app = create_app(settings)
    with TestClient(app) as client:
        books = client.get("/v1/catalogue").json()["books"]
    assert books[0]["id"] == "demo-book"
    assert books[0]["genres"] == []


def test_fresh_database_has_genres_column(tmp_path: Path) -> None:
    database_url = f"sqlite:///{(tmp_path / 'fresh.db').as_posix()}"
    engine = make_engine(database_url)
    Base.metadata.create_all(engine)
    engine.dispose()
    assert "genres" in _columns(database_url)
    assert _column_type(database_url, "genres") == "TEXT"


def test_backfill_genres_from_manifest_is_idempotent(
    app, settings: Settings, make_pack
) -> None:
    source = make_pack(
        "genres-pack",
        manifest_overrides={"genres": ["fantasy", "adventure"]},
    )
    with app.state.session_factory() as session:
        book = publish_pack(source, settings.content_dir, session)
        book.genres = "[]"
        session.commit()

    with app.state.session_factory() as session:
        assert backfill_genres(settings.content_dir, session) == 1
        session.commit()

    with app.state.session_factory() as session:
        stored = session.get(Book, "demo-book")
        assert stored is not None
        assert book_genres(stored) == ["fantasy", "adventure"]
        assert backfill_genres(settings.content_dir, session) == 0


def test_backfill_skips_invalid_manifests(
    app, settings: Settings, make_pack
) -> None:
    source = make_pack(
        "invalid-genres",
        manifest_overrides={"genres": ["fantasy"]},
    )
    with app.state.session_factory() as session:
        book = publish_pack(source, settings.content_dir, session, is_free=True)
        book.genres = "[]"
        session.commit()

    manifest_path = Path(settings.content_dir) / "demo-book" / "manifest.json"
    manifest_path.write_text(
        '{"genres": ["western"]}', encoding="utf-8"
    )

    with app.state.session_factory() as session:
        assert backfill_genres(settings.content_dir, session) == 0
        stored = session.get(Book, "demo-book")
        assert stored is not None
        assert book_genres(stored) == []


def test_backfill_skips_missing_manifest(
    app, settings: Settings, make_pack
) -> None:
    source = make_pack(
        "missing-manifest",
        manifest_overrides={"genres": ["fantasy"]},
    )
    with app.state.session_factory() as session:
        book = publish_pack(source, settings.content_dir, session, is_free=True)
        book.genres = "[]"
        session.commit()

    manifest_path = Path(settings.content_dir) / "demo-book" / "manifest.json"
    manifest_path.unlink()

    with app.state.session_factory() as session:
        assert backfill_genres(settings.content_dir, session) == 0