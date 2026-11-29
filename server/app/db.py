from __future__ import annotations

from pathlib import Path

from sqlalchemy import create_engine, inspect, text
from sqlalchemy.engine import Engine, make_url
from sqlalchemy.orm import DeclarativeBase, sessionmaker


class Base(DeclarativeBase):
    pass


def make_engine(database_url: str) -> Engine:
    url = make_url(database_url)
    if url.get_backend_name() == "sqlite":
        database = url.database
        if database and database != ":memory:":
            Path(database).parent.mkdir(parents=True, exist_ok=True)
        connect_args = {"check_same_thread": False}
    else:
        connect_args = {}
    return create_engine(database_url, connect_args=connect_args, future=True)


def make_session_factory(engine: Engine) -> sessionmaker:
    return sessionmaker(bind=engine, expire_on_commit=False, future=True)


def ensure_schema(engine: Engine) -> None:
    """Add columns create_all cannot add to an existing table."""
    inspector = inspect(engine)
    if "books" not in inspector.get_table_names():
        return
    columns = {column["name"] for column in inspector.get_columns("books")}
    if "genres" in columns:
        return
    with engine.begin() as connection:
        connection.execute(
            text(
                "ALTER TABLE books ADD COLUMN genres TEXT NOT NULL DEFAULT '[]'"
            )
        )
