"""Add user_lemma_script progress and exercise linkage.

Revision ID: 114_user_lemma_script_progress
Revises: 113_lemma_script_model
Create Date: 2026-04-14
"""

from alembic import op
import sqlalchemy as sa


revision = "114_user_lemma_script_progress"
down_revision = "113_lemma_script_model"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "user_lemma_script",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("lemma_id", sa.Integer(), nullable=False),
        sa.Column("script_id", sa.Integer(), nullable=False),
        sa.Column("created_time", sa.DateTime(), nullable=False),
        sa.Column("last_review_time", sa.DateTime(), nullable=True),
        sa.Column("leitner_bin", sa.Integer(), nullable=False),
        sa.Column("next_review_at", sa.DateTime(), nullable=True),
        sa.Column("graduated_at", sa.DateTime(), nullable=True),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"]),
        sa.ForeignKeyConstraint(["lemma_id"], ["lemma.id"]),
        sa.ForeignKeyConstraint(["script_id"], ["script.id"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id", "lemma_id", "script_id", name="uq_user_lemma_script_user_lemma_script"),
    )
    op.create_index(
        op.f("ix_user_lemma_script_user_id"),
        "user_lemma_script",
        ["user_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_lemma_script_lemma_id"),
        "user_lemma_script",
        ["lemma_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_lemma_script_script_id"),
        "user_lemma_script",
        ["script_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_lemma_script_next_review_at"),
        "user_lemma_script",
        ["next_review_at"],
        unique=False,
    )

    op.add_column(
        "exercise",
        sa.Column("user_lemma_script_id", sa.Integer(), nullable=True),
    )
    op.create_index(
        op.f("ix_exercise_user_lemma_script_id"),
        "exercise",
        ["user_lemma_script_id"],
        unique=False,
    )
    op.create_foreign_key(
        "fk_exercise_user_lemma_script_id",
        "exercise",
        "user_lemma_script",
        ["user_lemma_script_id"],
        ["id"],
    )
    op.alter_column("exercise", "user_lemma_id", existing_type=sa.INTEGER(), nullable=True)

    op.execute(
        """
        INSERT INTO user_lemma_script (
            user_id,
            lemma_id,
            script_id,
            created_time,
            last_review_time,
            leitner_bin,
            next_review_at,
            graduated_at
        )
        SELECT
            ul.user_id,
            ul.lemma_id,
            ls.script_id,
            ul.created_time,
            ul.last_review_time,
            ul.leitner_bin,
            ul.next_review_at,
            ul.graduated_at
        FROM user_lemma ul
        JOIN lemma l
          ON l.id = ul.lemma_id
        JOIN language_script ls
          ON ls.language_code = l.language_code
         AND ls.is_default = TRUE
        ON CONFLICT (user_id, lemma_id, script_id) DO NOTHING
        """
    )


def downgrade() -> None:
    op.drop_constraint("fk_exercise_user_lemma_script_id", "exercise", type_="foreignkey")
    op.drop_index(op.f("ix_exercise_user_lemma_script_id"), table_name="exercise")
    op.drop_column("exercise", "user_lemma_script_id")
    op.alter_column("exercise", "user_lemma_id", existing_type=sa.INTEGER(), nullable=False)

    op.drop_index(op.f("ix_user_lemma_script_next_review_at"), table_name="user_lemma_script")
    op.drop_index(op.f("ix_user_lemma_script_script_id"), table_name="user_lemma_script")
    op.drop_index(op.f("ix_user_lemma_script_lemma_id"), table_name="user_lemma_script")
    op.drop_index(op.f("ix_user_lemma_script_user_id"), table_name="user_lemma_script")
    op.drop_table("user_lemma_script")
