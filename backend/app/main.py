"""AITU Booking authentication API."""
from __future__ import annotations

import hashlib
import hmac
import os
import secrets
import smtplib
import ssl
from datetime import datetime, timedelta, timezone
from email.message import EmailMessage
from typing import Annotated
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, Header, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, String, select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column

def database_url() -> str:
    value = os.environ.get("DATABASE_URL")
    if not value:
        raise RuntimeError("DATABASE_URL is required")
    if value.startswith("postgresql://") or value.startswith("postgres://"):
        value = "postgresql+asyncpg://" + value.split("://", 1)[1]
    elif value.startswith("sqlite://"):
        value = "sqlite+aiosqlite://" + value.split("://", 1)[1]
    if value.startswith("postgresql+asyncpg://"):
        # Neon supplies sslmode=require in its connection string. asyncpg uses ssl=require.
        from sqlalchemy.engine import make_url
        url = make_url(value)
        options = dict(url.query)
        sslmode = options.pop("sslmode", None)
        if sslmode:
            if sslmode not in {"require", "verify-ca", "verify-full"}:
                raise ValueError("Neon PostgreSQL requires TLS")
            options["ssl"] = sslmode
        value = url.set(query=options).render_as_string(hide_password=False)
    return value


engine = create_async_engine(database_url(), pool_pre_ping=True)
SessionLocal = async_sessionmaker(engine, expire_on_commit=False)


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class Base(DeclarativeBase):
    pass


class User(Base):
    __tablename__ = "auth_users"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(200))
    email: Mapped[str] = mapped_column(String(320), unique=True, index=True)
    password_hash: Mapped[str] = mapped_column(String(256))
    verified: Mapped[bool] = mapped_column(Boolean, default=False)
    group_name: Mapped[str | None] = mapped_column(String(50), nullable=True)
    student_id: Mapped[str | None] = mapped_column(String(50), nullable=True)


class Verification(Base):
    __tablename__ = "auth_verifications"
    user_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id"), primary_key=True)
    code_hash: Mapped[str] = mapped_column(String(64))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    resend_after: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    attempts: Mapped[int] = mapped_column(Integer, default=0)


class LoginSession(Base):
    __tablename__ = "auth_sessions"
    token_hash: Mapped[str] = mapped_column(String(64), primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("auth_users.id"), index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Initial schema only. create_all does not alter existing tables.
    async with engine.begin() as connection:
        await connection.run_sync(Base.metadata.create_all)
    yield
    await engine.dispose()


app = FastAPI(title="AITU Booking Auth API", version="1.0.0", lifespan=lifespan)
origins = [item.strip() for item in os.getenv("CORS_ORIGINS", "http://localhost:3000,http://127.0.0.1:3000").split(",") if item.strip()]
if "*" in origins:
    raise RuntimeError("CORS_ORIGINS must list explicit origins")
app.add_middleware(CORSMiddleware, allow_origins=origins, allow_methods=["GET", "POST"], allow_headers=["Authorization", "Content-Type"])


async def db_session():
    async with SessionLocal() as db:
        yield db


Db = Annotated[AsyncSession, Depends(db_session)]


def normalize_email(value: str) -> str:
    email = value.strip().lower()
    local, separator, domain = email.partition("@")
    if not separator or not local or domain != "astanait.edu.kz" or "@" in domain:
        raise ValueError("Используй почту @astanait.edu.kz")
    return email


class EmailInput(BaseModel):
    email: str

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: str) -> str:
        return normalize_email(value)


class RegisterInput(EmailInput):
    name: str = Field(min_length=1, max_length=200)
    password: str = Field(min_length=8, max_length=1024)

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        name = value.strip()
        if not name:
            raise ValueError("Введи имя и фамилию")
        return name


class LoginInput(EmailInput):
    password: str


class VerifyInput(EmailInput):
    code: str = Field(pattern=r"^[0-9]{6}$")


class UserOutput(BaseModel):
    name: str
    email: str
    group: str | None = None
    student_id: str | None = None


def user_output(user: User) -> UserOutput:
    return UserOutput(name=user.name, email=user.email, group=user.group_name, student_id=user.student_id)


def password_hash(password: str, salt: bytes | None = None) -> str:
    salt = salt or secrets.token_bytes(16)
    derived = hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1)
    return f"{salt.hex()}:{derived.hex()}"


def password_matches(password: str, stored: str) -> bool:
    salt, expected = stored.split(":", 1)
    return hmac.compare_digest(password_hash(password, bytes.fromhex(salt)).split(":", 1)[1], expected)


def digest(value: str) -> str:
    return hashlib.sha256(value.encode()).hexdigest()


def send_code(email: str, code: str) -> None:
    host = os.getenv("SMTP_HOST")
    if not host:
        if os.getenv("AUTH_DEV_CODE") == "1" and os.getenv("ENVIRONMENT") == "development":
            return
        raise HTTPException(503, "Отправка почты не настроена")
    message = EmailMessage()
    message["Subject"] = "AITU Booking: код подтверждения"
    message["From"] = os.environ["SMTP_FROM"]
    message["To"] = email
    message.set_content(f"Код подтверждения AITU Booking: {code}. Действует 10 минут.")
    port = int(os.getenv("SMTP_PORT", "465"))
    with smtplib.SMTP_SSL(host, port, context=ssl.create_default_context(), timeout=10) as smtp:
        if os.getenv("SMTP_USER"):
            smtp.login(os.environ["SMTP_USER"], os.environ["SMTP_PASSWORD"])
        smtp.send_message(message)


async def issue_code(db: AsyncSession, user: User, existing: Verification | None = None) -> None:
    code = "123456" if os.getenv("AUTH_DEV_CODE") == "1" and os.getenv("ENVIRONMENT") == "development" else f"{secrets.randbelow(1_000_000):06d}"
    send_code(user.email, code)
    verification = existing or Verification(user_id=user.id)
    verification.code_hash = digest(code)
    verification.expires_at = utcnow() + timedelta(minutes=10)
    verification.resend_after = utcnow() + timedelta(seconds=30)
    verification.attempts = 0
    db.add(verification)
    await db.commit()


async def issue_token(db: AsyncSession, user: User) -> dict:
    token = secrets.token_urlsafe(32)
    db.add(LoginSession(token_hash=digest(token), user_id=user.id, expires_at=utcnow() + timedelta(days=7)))
    await db.commit()
    return {"access_token": token, "token_type": "bearer", "user": user_output(user).model_dump()}


@app.get("/health")
def health() -> dict:
    return {"status": "ok"}


@app.post("/auth/register", status_code=status.HTTP_202_ACCEPTED)
async def register(data: RegisterInput, db: Db) -> dict:
    if await db.scalar(select(User).where(User.email == data.email)):
        raise HTTPException(409, "Аккаунт с такой почтой уже существует")
    user = User(name=data.name, email=data.email, password_hash=password_hash(data.password))
    db.add(user)
    await db.commit()
    await db.refresh(user)
    try:
        await issue_code(db, user)
    except Exception:
        await db.delete(user)
        await db.commit()
        raise
    return {"email": user.email, "resend_after_seconds": 30}


@app.post("/auth/verify-email")
async def verify_email(data: VerifyInput, db: Db) -> dict:
    user = await db.scalar(select(User).where(User.email == data.email))
    verification = await db.get(Verification, user.id) if user else None
    if not user or not verification or user.verified:
        raise HTTPException(400, "Код не найден")
    if verification.expires_at.replace(tzinfo=timezone.utc) < utcnow():
        raise HTTPException(400, "Срок действия кода истёк")
    if verification.attempts >= 5:
        raise HTTPException(429, "Слишком много попыток. Запроси новый код")
    if not hmac.compare_digest(verification.code_hash, digest(data.code)):
        verification.attempts += 1
        await db.commit()
        raise HTTPException(400, "Неверный код. Попробуй ещё раз")
    user.verified = True
    await db.delete(verification)
    await db.commit()
    return await issue_token(db, user)


@app.post("/auth/resend-code", status_code=status.HTTP_202_ACCEPTED)
async def resend_code(data: EmailInput, db: Db) -> dict:
    user = await db.scalar(select(User).where(User.email == data.email))
    verification = await db.get(Verification, user.id) if user and not user.verified else None
    if not verification:
        raise HTTPException(400, "Неподтверждённый аккаунт не найден")
    if verification.resend_after.replace(tzinfo=timezone.utc) > utcnow():
        raise HTTPException(429, "Повторная отправка пока недоступна")
    await issue_code(db, user, verification)
    return {"email": user.email, "resend_after_seconds": 30}


@app.post("/auth/login")
async def login(data: LoginInput, db: Db) -> dict:
    user = await db.scalar(select(User).where(User.email == data.email))
    if not user or not password_matches(data.password, user.password_hash):
        raise HTTPException(401, "Неверная почта или пароль")
    if not user.verified:
        raise HTTPException(403, "Подтверди почту")
    return await issue_token(db, user)


async def authorized(db: Db, authorization: Annotated[str | None, Header()] = None) -> tuple[User, LoginSession]:
    token = authorization.removeprefix("Bearer ") if authorization and authorization.startswith("Bearer ") else ""
    session = await db.get(LoginSession, digest(token)) if token else None
    if not session or session.expires_at.replace(tzinfo=timezone.utc) < utcnow():
        raise HTTPException(401, "Требуется вход")
    user = await db.get(User, session.user_id)
    if not user:
        raise HTTPException(401, "Требуется вход")
    return user, session


@app.get("/auth/me", response_model=UserOutput)
async def me(current: Annotated[tuple[User, LoginSession], Depends(authorized)]) -> UserOutput:
    return user_output(current[0])


@app.post("/auth/logout", status_code=204)
async def logout(current: Annotated[tuple[User, LoginSession], Depends(authorized)], db: Db) -> None:
    await db.delete(current[1])
    await db.commit()
