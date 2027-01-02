"""Registration, email code, login and sessions."""
from __future__ import annotations

import hashlib
import hmac
import os
import secrets
import smtplib
import ssl
from datetime import timedelta, timezone
from email.message import EmailMessage
from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, status
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from .config import settings
from .db import Db, utcnow
from .models import LoginSession, Role, User, Verification

router = APIRouter(tags=["auth"])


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
    role: Role = Role.student


def user_output(user: User) -> UserOutput:
    return UserOutput(name=user.name, email=user.email, group=user.group_name, student_id=user.student_id, role=user.role)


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
        if settings.dev_code:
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
    code = "123456" if settings.dev_code else f"{secrets.randbelow(1_000_000):06d}"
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


@router.post("/auth/register", status_code=status.HTTP_202_ACCEPTED)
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


@router.post("/auth/verify-email")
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


@router.post("/auth/resend-code", status_code=status.HTTP_202_ACCEPTED)
async def resend_code(data: EmailInput, db: Db) -> dict:
    user = await db.scalar(select(User).where(User.email == data.email))
    verification = await db.get(Verification, user.id) if user and not user.verified else None
    if not verification:
        raise HTTPException(400, "Неподтверждённый аккаунт не найден")
    if verification.resend_after.replace(tzinfo=timezone.utc) > utcnow():
        raise HTTPException(429, "Повторная отправка пока недоступна")
    await issue_code(db, user, verification)
    return {"email": user.email, "resend_after_seconds": 30}


@router.post("/auth/login")
async def login(data: LoginInput, db: Db) -> dict:
    user = await db.scalar(select(User).where(User.email == data.email))
    if not user or not password_matches(data.password, user.password_hash):
        raise HTTPException(401, "Неверная почта или пароль")
    if not user.verified:
        raise HTTPException(403, "Подтверди почту")
    return await issue_token(db, user)


async def session_for_token(db: AsyncSession, token: str) -> tuple[User, LoginSession] | None:
    """User and session for a bearer token, or None if it is unknown or expired."""
    session = await db.get(LoginSession, digest(token)) if token else None
    if not session or session.expires_at.replace(tzinfo=timezone.utc) < utcnow():
        return None
    user = await db.get(User, session.user_id)
    return (user, session) if user else None


async def authorized(db: Db, authorization: Annotated[str | None, Header()] = None) -> tuple[User, LoginSession]:
    token = authorization.removeprefix("Bearer ") if authorization and authorization.startswith("Bearer ") else ""
    current = await session_for_token(db, token)
    if current is None:
        raise HTTPException(401, "Требуется вход")
    return current


@router.get("/auth/me", response_model=UserOutput)
async def me(current: Annotated[tuple[User, LoginSession], Depends(authorized)]) -> UserOutput:
    return user_output(current[0])


@router.post("/auth/logout", status_code=204)
async def logout(current: Annotated[tuple[User, LoginSession], Depends(authorized)], db: Db) -> None:
    await db.delete(current[1])
    await db.commit()


CurrentUser = Annotated[tuple[User, LoginSession], Depends(authorized)]


def require_role(*roles: Role):
    """Dependency for endpoints that only some roles may call, e.g. require_role(Role.admin)."""

    async def check(current: CurrentUser) -> User:
        if current[0].role not in roles:
            raise HTTPException(403, "Недостаточно прав")
        return current[0]

    return check
