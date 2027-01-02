"""AITU Booking API: application setup."""
from __future__ import annotations

from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from . import auth, bookings, consultations, rooms
from .config import settings
from .db import Base, SessionLocal, engine, utcnow
from .models import LoginSession, User, Verification

__all__ = ["app", "SessionLocal", "User", "Verification", "LoginSession", "utcnow"]


@asynccontextmanager
async def lifespan(app: FastAPI):
    # PostgreSQL schema comes from Alembic (alembic upgrade head).
    # SQLite is only used by unit tests, there the tables are created directly.
    if engine.dialect.name == "sqlite":
        async with engine.begin() as connection:
            await connection.run_sync(Base.metadata.create_all)
    yield
    await engine.dispose()


app = FastAPI(title="AITU Booking API", version="0.2.0", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_methods=["GET", "POST", "PATCH", "DELETE"],
    allow_headers=["Authorization", "Content-Type"],
)
app.include_router(auth.router)
app.include_router(rooms.router)
app.include_router(bookings.router)
app.include_router(consultations.router)


@app.get("/health")
def health() -> dict:
    return {"status": "ok"}
