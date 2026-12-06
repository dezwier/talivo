"""Drop legacy user_lemma table and exercise linkage.

Revision ID: 118_drop_legacy_user_lemma
Revises: 117_fix_legacy_topic_owner_rows
Create Date: 2026-04-15
"""

import sqlalchemy as sa

from alembic import op

revision = "118_drop_legacy_user_lemma"
down_revision = "117_fix_legacy_topic_owner_rows"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Legacy linkage was migrated to exercise.user_lemma_script_id in 114/115.
    op.execute(sa.text("ALTER TABLE exercise DROP COLUMN IF EXISTS user_lemma_id CASCADE"))
    op.execute(sa.text("DROP TABLE IF EXISTS user_lemma CASCADE"))


def downgrade() -> None:
    op.create_table(
        "user_lemma",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("lemma_id", sa.Integer(), nullable=False),
        sa.Column("created_time", sa.DateTime(), nullable=False),
        sa.Column("last_review_time", sa.DateTime(), nullable=True),
        sa.Column("leitner_bin", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("next_review_at", sa.DateTime(), nullable=True),
        sa.Column("graduated_at", sa.DateTime(), nullable=True),
        sa.ForeignKeyConstraint(["lemma_id"], ["lemma.id"]),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_user_lemma_user_id", "user_lemma", ["user_id"], unique=False)
    op.create_index("ix_user_lemma_lemma_id", "user_lemma", ["lemma_id"], unique=False)

    op.add_column("exercise", sa.Column("user_lemma_id", sa.Integer(), nullable=True))
    op.create_foreign_key(
        "fk_exercise_user_lemma_id",
        "exercise",
        "user_lemma",
        ["user_lemma_id"],
        ["id"],
    )
    op.create_index("ix_exercise_user_lemma_id", "exercise", ["user_lemma_id"], unique=False)
