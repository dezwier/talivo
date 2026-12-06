"""Allow 'practice' in lesson.kind check constraint.

Revision ID: 128_allow_practice_lesson_kind
Revises: 127_script_lfs_ge_12
Create Date: 2026-05-06
"""

# pylint: disable=no-member
import sqlalchemy as sa

from alembic import op

revision = "128_allow_practice_lesson_kind"
down_revision = "127_script_lfs_ge_12"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_constraint("lesson_kind_check", "lesson", type_="check")
    op.create_check_constraint(
        "lesson_kind_check",
        "lesson",
        "kind IN ('new', 'learned', 'practice', 'all')",
    )


def downgrade() -> None:
    # Safety: normalize unsupported values before restoring old constraint.
    connection = op.get_bind()
    connection.execute(
        sa.text("UPDATE lesson SET kind = 'learned' WHERE kind = 'practice'"),
    )
    op.drop_constraint("lesson_kind_check", "lesson", type_="check")
    op.create_check_constraint(
        "lesson_kind_check",
        "lesson",
        "kind IN ('new', 'learned', 'all')",
    )
