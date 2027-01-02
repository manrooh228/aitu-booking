"""Teacher consultations: teacher profiles, "my teachers" links, slots and student bookings.

Revision ID: 0003
Revises: 0002
Create Date: 2027-01-02
"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision = "0003"
down_revision = "0002"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Slots of one teacher never overlap (same idea as room reservations in 0002).
    op.create_table('consultation_slots',
    sa.Column('id', sa.Integer(), nullable=False),
    sa.Column('teacher_id', sa.Integer(), nullable=False),
    sa.Column('start_at', sa.DateTime(timezone=True), nullable=False),
    sa.Column('end_at', sa.DateTime(timezone=True), nullable=False),
    sa.Column('location', sa.String(length=100), nullable=True),
    sa.Column('cancelled', sa.Boolean(), server_default=sa.text('false'), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    postgresql.ExcludeConstraint((sa.column('teacher_id'), '='), (sa.text("tstzrange(start_at, end_at, '[)')"), '&&'), where=sa.text('NOT cancelled'), using='gist', name='no_overlapping_consultation_slots'),
    sa.CheckConstraint('end_at > start_at', name=op.f('ck_consultation_slots_end_after_start')),
    sa.ForeignKeyConstraint(['teacher_id'], ['auth_users.id'], name=op.f('fk_consultation_slots_teacher_id_auth_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_consultation_slots'))
    )
    op.create_index(op.f('ix_consultation_slots_teacher_id'), 'consultation_slots', ['teacher_id'], unique=False)
    op.create_table('student_teachers',
    sa.Column('student_id', sa.Integer(), nullable=False),
    sa.Column('teacher_id', sa.Integer(), nullable=False),
    sa.ForeignKeyConstraint(['student_id'], ['auth_users.id'], name=op.f('fk_student_teachers_student_id_auth_users'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['teacher_id'], ['auth_users.id'], name=op.f('fk_student_teachers_teacher_id_auth_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('student_id', 'teacher_id', name=op.f('pk_student_teachers'))
    )
    op.create_table('teacher_profiles',
    sa.Column('user_id', sa.Integer(), nullable=False),
    sa.Column('department', sa.String(length=200), server_default='', nullable=False),
    sa.Column('office', sa.String(length=50), nullable=True),
    sa.ForeignKeyConstraint(['user_id'], ['auth_users.id'], name=op.f('fk_teacher_profiles_user_id_auth_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('user_id', name=op.f('pk_teacher_profiles'))
    )
    op.create_table('consultation_bookings',
    sa.Column('id', sa.Integer(), nullable=False),
    sa.Column('slot_id', sa.Integer(), nullable=False),
    sa.Column('student_id', sa.Integer(), nullable=False),
    sa.Column('status', sa.Enum('confirmed', 'cancelled', name='consultation_status', native_enum=False, create_constraint=True, length=20), server_default='confirmed', nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('cancelled_at', sa.DateTime(timezone=True), nullable=True),
    sa.ForeignKeyConstraint(['slot_id'], ['consultation_slots.id'], name=op.f('fk_consultation_bookings_slot_id_consultation_slots'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['student_id'], ['auth_users.id'], name=op.f('fk_consultation_bookings_student_id_auth_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_consultation_bookings'))
    )
    op.create_index(op.f('ix_consultation_bookings_slot_id'), 'consultation_bookings', ['slot_id'], unique=False)
    op.create_index(op.f('ix_consultation_bookings_student_id'), 'consultation_bookings', ['student_id'], unique=False)
    # One slot = one student: only one confirmed booking per slot.
    op.create_index('uq_consultation_bookings_one_per_slot', 'consultation_bookings', ['slot_id'], unique=True, postgresql_where=sa.text("status = 'confirmed'"), sqlite_where=sa.text("status = 'confirmed'"))


def downgrade() -> None:
    op.drop_index('uq_consultation_bookings_one_per_slot', table_name='consultation_bookings', postgresql_where=sa.text("status = 'confirmed'"), sqlite_where=sa.text("status = 'confirmed'"))
    op.drop_index(op.f('ix_consultation_bookings_student_id'), table_name='consultation_bookings')
    op.drop_index(op.f('ix_consultation_bookings_slot_id'), table_name='consultation_bookings')
    op.drop_table('consultation_bookings')
    op.drop_table('teacher_profiles')
    op.drop_table('student_teachers')
    op.drop_index(op.f('ix_consultation_slots_teacher_id'), table_name='consultation_slots')
    op.drop_table('consultation_slots')
