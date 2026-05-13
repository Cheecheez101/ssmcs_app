from __future__ import annotations

from collections.abc import Iterator
from contextlib import contextmanager

from sqlalchemy import Engine, create_engine
from sqlalchemy.orm import Session, sessionmaker

from config import settings
from db.schema import metadata


def _to_sync_database_url(url: str) -> str:
    """
    Normalizes the database URL for synchronous SQLAlchemy usage.
    Ensures that async drivers are replaced with their sync counterparts
    and corrects common naming mistakes for the psycopg driver.
    """
    # Replace asyncpg with psycopg for synchronous engine
    if url.startswith("postgresql+asyncpg://"):
        return url.replace("postgresql+asyncpg://", "postgresql+psycopg://", 1)

    # Correct 'pysycopg' to 'psycopg' (SQLAlchemy dialect name for psycopg v3 is 'psycopg')
    if url.startswith("postgresql+pysycopg://"):
        return url.replace("postgresql+pysycopg://", "postgresql+psycopg://", 1)

    return url


# Create engine for synchronous database access
engine: Engine = create_engine(
    _to_sync_database_url(settings.database_url),
    pool_pre_ping=True,
)

SessionLocal = sessionmaker(bind=engine, autoflush=False, autocommit=False, expire_on_commit=False)


@contextmanager
def get_session() -> Iterator[Session]:
    session = SessionLocal()
    try:
        yield session
    finally:
        session.close()


def initialize_database() -> None:
    # This will create tables in your Postgres database if they don't exist
    metadata.create_all(bind=engine)


# Initialize schema on module load
initialize_database()
