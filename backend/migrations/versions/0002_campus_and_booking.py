"""User roles, campus (buildings, floors, rooms, classes) and room reservations.

Revision ID: 0002
Revises: 0001
Create Date: 2027-01-02
"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision = "0002"
down_revision = "0001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Roles. Everyone who exists already is a student; admins are set by hand for now.
    op.add_column(
        "auth_users",
        sa.Column("role", sa.String(20), nullable=False, server_default="student"),
    )
    op.create_check_constraint(
        "ck_auth_users_user_role", "auth_users", "role IN ('student', 'teacher', 'admin')"
    )

    op.create_table(
        "buildings",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("code", sa.String(20), nullable=False),
        sa.Column("name", sa.String(200), nullable=False),
        sa.PrimaryKeyConstraint("id", name="pk_buildings"),
        sa.UniqueConstraint("code", name="uq_buildings_code"),
    )

    op.create_table(
        "floors",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("building_id", sa.Integer(), nullable=False),
        sa.Column("number", sa.Integer(), nullable=False),
        sa.ForeignKeyConstraint(["building_id"], ["buildings.id"], name="fk_floors_building_id_buildings", ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id", name="pk_floors"),
        sa.UniqueConstraint("building_id", "number", name="uq_floors_building_id"),
    )
    op.create_index("ix_floors_building_id", "floors", ["building_id"])

    op.create_table(
        "rooms",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("floor_id", sa.Integer(), nullable=False),
        sa.Column("code", sa.String(30), nullable=False),
        sa.Column("section", sa.String(20), nullable=False),
        sa.Column("number", sa.String(20), nullable=False),
        sa.Column("kind", sa.String(50), nullable=False, server_default="classroom"),
        sa.Column("capacity", sa.Integer(), nullable=True),
        sa.Column("bookable", sa.Boolean(), nullable=False, server_default=sa.text("true")),
        sa.Column("active", sa.Boolean(), nullable=False, server_default=sa.text("true")),
        sa.CheckConstraint("capacity IS NULL OR capacity > 0", name="ck_rooms_capacity_positive"),
        sa.ForeignKeyConstraint(["floor_id"], ["floors.id"], name="fk_rooms_floor_id_floors", ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id", name="pk_rooms"),
        sa.UniqueConstraint("code", name="uq_rooms_code"),
    )
    op.create_index("ix_rooms_floor_id", "rooms", ["floor_id"])

    op.create_table(
        "class_sessions",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("room_id", sa.Integer(), nullable=False),
        sa.Column("title", sa.String(200), nullable=False),
        sa.Column("start_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("end_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("end_at > start_at", name="ck_class_sessions_end_after_start"),
        sa.ForeignKeyConstraint(["room_id"], ["rooms.id"], name="fk_class_sessions_room_id_rooms", ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id", name="pk_class_sessions"),
    )
    op.create_index("ix_class_sessions_room_id", "class_sessions", ["room_id"])

    # btree_gist lets a GiST index compare plain integers (room_id WITH =).
    op.execute("CREATE EXTENSION IF NOT EXISTS btree_gist")

    op.create_table(
        "reservations",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("room_id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("start_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("end_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("status", sa.String(20), nullable=False, server_default="confirmed"),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column("cancelled_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("end_at > start_at", name="ck_reservations_end_after_start"),
        sa.CheckConstraint("status IN ('confirmed', 'cancelled')", name="ck_reservations_reservation_status"),
        sa.ForeignKeyConstraint(["room_id"], ["rooms.id"], name="fk_reservations_room_id_rooms", ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["user_id"], ["auth_users.id"], name="fk_reservations_user_id_auth_users", ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id", name="pk_reservations"),
        postgresql.ExcludeConstraint(
            ("room_id", "="),
            (sa.text("tstzrange(start_at, end_at, '[)')"), "&&"),
            name="no_overlapping_reservations",
            using="gist",
            where=sa.text("status = 'confirmed'"),
        ),
    )
    op.create_index("ix_reservations_room_id", "reservations", ["room_id"])
    op.create_index("ix_reservations_user_id", "reservations", ["user_id"])


def downgrade() -> None:
    op.drop_table("reservations")
    op.drop_table("class_sessions")
    op.drop_table("rooms")
    op.drop_table("floors")
    op.drop_table("buildings")
    op.drop_constraint("ck_auth_users_user_role", "auth_users", type_="check")
    op.drop_column("auth_users", "role")
