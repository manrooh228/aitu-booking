"""Small admin commands until the admin panel can do this (AIT-37).

    docker compose exec api python -m app.manage role someone@astanait.edu.kz teacher --department "Software Engineering" --office C1.3.345
    docker compose exec api python -m app.manage role someone@astanait.edu.kz admin
    docker compose exec api python -m app.manage link 240078@astanait.edu.kz someone@astanait.edu.kz
    docker compose exec api python -m app.manage users
"""
from __future__ import annotations

import argparse
import asyncio
import sys

from sqlalchemy import select

from .db import SessionLocal, engine
from .models import Role, StudentTeacher, TeacherProfile, User


async def find(db, email: str) -> User:
    user = await db.scalar(select(User).where(User.email == email.strip().lower()))
    if user is None:
        sys.exit(f"No user {email}. They have to register in the app first.")
    return user


async def set_role(email: str, role: str, department: str | None, office: str | None) -> None:
    async with SessionLocal() as db:
        user = await find(db, email)
        user.role = Role(role)
        if user.role == Role.teacher:
            profile = await db.get(TeacherProfile, user.id) or TeacherProfile(user_id=user.id)
            if department is not None:
                profile.department = department
            if office is not None:
                profile.office = office
            db.add(profile)
        await db.commit()
        print(f"{user.email}: role {user.role.value}")


async def link(student_email: str, teacher_email: str) -> None:
    async with SessionLocal() as db:
        student, teacher = await find(db, student_email), await find(db, teacher_email)
        if teacher.role != Role.teacher:
            sys.exit(f"{teacher.email} is not a teacher")
        if await db.get(StudentTeacher, (student.id, teacher.id)) is None:
            db.add(StudentTeacher(student_id=student.id, teacher_id=teacher.id))
            await db.commit()
        print(f"{teacher.email} now teaches {student.email}")


async def users() -> None:
    async with SessionLocal() as db:
        for user in (await db.scalars(select(User).order_by(User.role, User.email))).all():
            print(f"{user.role.value:8} {user.email:40} {user.name}")


async def main(argv: list[str]) -> None:
    parser = argparse.ArgumentParser(prog="python -m app.manage")
    commands = parser.add_subparsers(dest="command", required=True)
    role = commands.add_parser("role", help="set a user's role")
    role.add_argument("email")
    role.add_argument("role", choices=[r.value for r in Role])
    role.add_argument("--department")
    role.add_argument("--office")
    link_cmd = commands.add_parser("link", help="mark a teacher as one of a student's teachers")
    link_cmd.add_argument("student")
    link_cmd.add_argument("teacher")
    commands.add_parser("users", help="list users and roles")
    args = parser.parse_args(argv)
    try:
        if args.command == "role":
            await set_role(args.email, args.role, args.department, args.office)
        elif args.command == "link":
            await link(args.student, args.teacher)
        else:
            await users()
    finally:
        await engine.dispose()


if __name__ == "__main__":
    asyncio.run(main(sys.argv[1:]))
