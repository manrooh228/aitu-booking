"""Database engine, session factory and declarative base."""
from __future__ import annotations

import os
from datetime import datetime, timezone
from typing import Annotated

from fastapi import Depends
from sqlalchemy import MetaData
from sqlalchemy.engine import make_url
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase


def database_url() -> str:
    value = os.environ.get("DATABASE_URL")
    if not value:
        raise RuntimeError("DATABASE_URL is required")
    if value.startswith("postgresql://") or value.startswith("postgres://"):
        value = "postgresql+asyncpg://" + value.split("://", 1)[1]
    elif value.startswith("sqlite://"):
        value = "sqlite+aiosqlite://" + value.split("://", 1)[1]
    if value.startswith("postgresql+asyncpg://"):
        # Hosted PostgreSQL gives sslmode=require, asyncpg expects ssl=require.
        url = make_url(value)
        options = dict(url.query)
        sslmode = options.pop("sslmode", None)
        if sslmode:
            if sslmode not in {"require", "verify-ca", "verify-full"}:
                raise ValueError("PostgreSQL connection must use TLS")
            options["ssl"] = sslmode
        value = url.set(query=options).render_as_string(hide_password=False)
    return value


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


# Fixed names, so Alembic migrations stay the same on every machine.
NAMING = {
    "ix": "ix_%(column_0_label)s",
    "uq": "uq_%(table_name)s_%(column_0_name)s",
    "ck": "ck_%(table_name)s_%(constraint_name)s",
    "fk": "fk_%(table_name)s_%(column_0_name)s_%(referred_table_name)s",
    "pk": "pk_%(table_name)s",
}


class Base(DeclarativeBase):
    metadata = MetaData(naming_convention=NAMING)


engine = create_async_engine(database_url(), pool_pre_ping=True)
SessionLocal = async_sessionmaker(engine, expire_on_commit=False)


async def db_session():
    async with SessionLocal() as db:
        yield db


Db = Annotated[AsyncSession, Depends(db_session)]
