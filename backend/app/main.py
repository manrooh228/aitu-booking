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

from fastapi import Depends, FastAPI, Header, HTTPException, status
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, String, create_engine, select
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column, sessionmaker

DATABASE_URL = os.getenv("DATABASE_URL", "sqlite:///./aitu_auth.db")
if DATABASE_URL.startswith("sqlite"):
    engine = create_engine(DATABASE_URL, connect_args={"check_same_thread": False})
else:
    engine = create_engine(DATABASE_URL, pool_pre_ping=True)
SessionLocal = sessionmaker(engine, expire_on_commit=False)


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


Base.metadata.create_all(engine)
app = FastAPI(title="AITU Booking Auth API", version="1.0.0")


def db_session():
    with SessionLocal() as db:
        yield db


Db = Annotated[Session, Depends(db_session)]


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


def issue_code(db: Session, user: User, existing: Verification | None = None) -> None:
    code = "123456" if os.getenv("AUTH_DEV_CODE") == "1" and os.getenv("ENVIRONMENT") == "development" else f"{secrets.randbelow(1_000_000):06d}"
    send_code(user.email, code)
    verification = existing or Verification(user_id=user.id)
    verification.code_hash = digest(code)
    verification.expires_at = utcnow() + timedelta(minutes=10)
    verification.resend_after = utcnow() + timedelta(seconds=30)
    verification.attempts = 0
    db.add(verification)
    db.commit()


def issue_token(db: Session, user: User) -> dict:
    token = secrets.token_urlsafe(32)
    db.add(LoginSession(token_hash=digest(token), user_id=user.id, expires_at=utcnow() + timedelta(days=7)))
    db.commit()
    return {"access_token": token, "token_type": "bearer", "user": user_output(user).model_dump()}


@app.get("/health")
def health() -> dict:
    return {"status": "ok"}


@app.post("/auth/register", status_code=status.HTTP_202_ACCEPTED)
def register(data: RegisterInput, db: Db) -> dict:
    if db.scalar(select(User).where(User.email == data.email)):
        raise HTTPException(409, "Аккаунт с такой почтой уже существует")
    user = User(name=data.name, email=data.email, password_hash=password_hash(data.password))
    db.add(user)
    db.commit()
    db.refresh(user)
    try:
        issue_code(db, user)
    except Exception:
        db.delete(user)
        db.commit()
        raise
    return {"email": user.email, "resend_after_seconds": 30}


@app.post("/auth/verify-email")
def verify_email(data: VerifyInput, db: Db) -> dict:
    user = db.scalar(select(User).where(User.email == data.email))
    verification = db.get(Verification, user.id) if user else None
    if not user or not verification or user.verified:
        raise HTTPException(400, "Код не найден")
    if verification.expires_at.replace(tzinfo=timezone.utc) < utcnow():
        raise HTTPException(400, "Срок действия кода истёк")
    if verification.attempts >= 5:
        raise HTTPException(429, "Слишком много попыток. Запроси новый код")
    if not hmac.compare_digest(verification.code_hash, digest(data.code)):
        verification.attempts += 1
        db.commit()
        raise HTTPException(400, "Неверный код. Попробуй ещё раз")
    user.verified = True
    db.delete(verification)
    db.commit()
    return issue_token(db, user)


@app.post("/auth/resend-code", status_code=status.HTTP_202_ACCEPTED)
def resend_code(data: EmailInput, db: Db) -> dict:
    user = db.scalar(select(User).where(User.email == data.email))
    verification = db.get(Verification, user.id) if user and not user.verified else None
    if not verification:
        raise HTTPException(400, "Неподтверждённый аккаунт не найден")
    if verification.resend_after.replace(tzinfo=timezone.utc) > utcnow():
        raise HTTPException(429, "Повторная отправка пока недоступна")
    issue_code(db, user, verification)
    return {"email": user.email, "resend_after_seconds": 30}


@app.post("/auth/login")
def login(data: LoginInput, db: Db) -> dict:
    user = db.scalar(select(User).where(User.email == data.email))
    if not user or not password_matches(data.password, user.password_hash):
        raise HTTPException(401, "Неверная почта или пароль")
    if not user.verified:
        raise HTTPException(403, "Подтверди почту")
    return issue_token(db, user)


def authorized(db: Db, authorization: Annotated[str | None, Header()] = None) -> tuple[User, LoginSession]:
    token = authorization.removeprefix("Bearer ") if authorization and authorization.startswith("Bearer ") else ""
    session = db.get(LoginSession, digest(token)) if token else None
    if not session or session.expires_at.replace(tzinfo=timezone.utc) < utcnow():
        raise HTTPException(401, "Требуется вход")
    user = db.get(User, session.user_id)
    if not user:
        raise HTTPException(401, "Требуется вход")
    return user, session


@app.get("/auth/me", response_model=UserOutput)
def me(current: Annotated[tuple[User, LoginSession], Depends(authorized)]) -> UserOutput:
    return user_output(current[0])


@app.post("/auth/logout", status_code=204)
def logout(current: Annotated[tuple[User, LoginSession], Depends(authorized)], db: Db) -> None:
    db.delete(current[1])
    db.commit()
