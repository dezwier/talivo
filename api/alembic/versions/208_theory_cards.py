"""Theory cards: the Course as a deck of atomic cards per language pair (app/models/theory_card.py).

New tables beside the old grammar_* ones, which stay for app builds in use: the catalog and card
content (theory_card), each card's question bank (theory_question, retired not deleted), a user's
deck with Leitner bins (user_theory_card) and the generation a user follows per pair
(user_course). Exercises point at a deck entry and a question. The nightly jobs note failures
(theory_card.card_failed_at / image_failed_at, course_catalog_failure per pair) to try others first.

Revision ID: 208_theory_cards
Revises: 207_language_speakers
"""

import sqlalchemy as sa

from alembic import op

revision = "208_theory_cards"
down_revision = "207_language_speakers"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "theory_card",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("native_language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False),
        sa.Column("learning_language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False),
        sa.Column("generation", sa.Integer(), nullable=False),
        sa.Column("step", sa.Integer(), nullable=False),
        sa.Column("name", sa.String(), nullable=False),
        sa.Column("cefr", sa.String(length=4), nullable=False),
        sa.Column("scope", sa.String(), nullable=False),
        sa.Column("example", sa.String(), nullable=False),
        sa.Column("catalog_llm_model", sa.String(length=128), nullable=False),
        sa.Column("time_inserted", sa.DateTime(), nullable=False),
        sa.Column("content", sa.JSON(), nullable=True),
        sa.Column("card_llm_model", sa.String(length=128), nullable=True),
        sa.Column("card_time_inserted", sa.DateTime(), nullable=True),
        sa.Column("image_path", sa.String(length=255), nullable=True),
        sa.Column("image_mtime", sa.Integer(), nullable=True),
        sa.Column("image_model", sa.String(length=64), nullable=True),
        sa.Column("card_failed_at", sa.DateTime(), nullable=True),
        sa.Column("image_failed_at", sa.DateTime(), nullable=True),
        sa.UniqueConstraint(
            "native_language_code", "learning_language_code", "generation", "name",
            name="uq_theory_card_pair_generation_name",
        ),
    )
    op.create_index("ix_theory_card_native_language_code", "theory_card", ["native_language_code"])
    op.create_index("ix_theory_card_learning_language_code", "theory_card", ["learning_language_code"])

    op.create_table(
        "theory_question",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("theory_card_id", sa.Integer(), sa.ForeignKey("theory_card.id", ondelete="CASCADE"), nullable=False),
        sa.Column("slug", sa.String(length=128), nullable=False),
        sa.Column("type", sa.String(length=16), nullable=False),
        sa.Column("kind", sa.String(length=16), nullable=False),
        sa.Column("prompt", sa.String(), nullable=False),
        sa.Column("explain", sa.String(), nullable=False, server_default=""),
        sa.Column("payload", sa.JSON(), nullable=False),
        sa.Column("printable", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("sort_order", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("llm_model", sa.String(length=128), nullable=False),
        sa.Column("time_inserted", sa.DateTime(), nullable=False),
        sa.Column("retired_at", sa.DateTime(), nullable=True),
    )
    op.create_index("ix_theory_question_theory_card_id", "theory_question", ["theory_card_id"])

    op.create_table(
        "user_theory_card",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False),
        sa.Column("theory_card_id", sa.Integer(), sa.ForeignKey("theory_card.id"), nullable=False),
        sa.Column("created_time", sa.DateTime(), nullable=False),
        sa.Column("last_review_time", sa.DateTime(), nullable=True),
        sa.Column("leitner_bin", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("next_review_at", sa.DateTime(), nullable=True),
        sa.Column("graduated_at", sa.DateTime(), nullable=True),
        sa.UniqueConstraint("user_id", "theory_card_id", name="uq_user_theory_card"),
    )
    op.create_index("ix_user_theory_card_user_id", "user_theory_card", ["user_id"])
    op.create_index("ix_user_theory_card_theory_card_id", "user_theory_card", ["theory_card_id"])
    op.create_index("ix_user_theory_card_next_review_at", "user_theory_card", ["next_review_at"])

    op.create_table(
        "user_course",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False),
        sa.Column("native_language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False),
        sa.Column("learning_language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False),
        sa.Column("generation", sa.Integer(), nullable=False),
        sa.Column("time_inserted", sa.DateTime(), nullable=False),
        sa.UniqueConstraint(
            "user_id", "native_language_code", "learning_language_code", name="uq_user_course_pair"
        ),
    )

    op.create_table(
        "course_catalog_failure",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("native_language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False),
        sa.Column("learning_language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False),
        sa.Column("failed_at", sa.DateTime(), nullable=False),
        sa.UniqueConstraint(
            "native_language_code", "learning_language_code", name="uq_course_catalog_failure_pair"
        ),
    )

    op.add_column("exercise", sa.Column("user_theory_card_id", sa.Integer(), nullable=True))
    op.add_column("exercise", sa.Column("theory_question_id", sa.Integer(), nullable=True))
    op.create_foreign_key(
        "fk_exercise_user_theory_card", "exercise", "user_theory_card", ["user_theory_card_id"], ["id"]
    )
    op.create_foreign_key(
        "fk_exercise_theory_question", "exercise", "theory_question", ["theory_question_id"], ["id"]
    )
    op.create_index("ix_exercise_user_theory_card_id", "exercise", ["user_theory_card_id"])
    op.create_index("ix_exercise_theory_question_id", "exercise", ["theory_question_id"])


def downgrade() -> None:
    op.drop_index("ix_exercise_theory_question_id", table_name="exercise")
    op.drop_index("ix_exercise_user_theory_card_id", table_name="exercise")
    op.drop_constraint("fk_exercise_theory_question", "exercise", type_="foreignkey")
    op.drop_constraint("fk_exercise_user_theory_card", "exercise", type_="foreignkey")
    op.drop_column("exercise", "theory_question_id")
    op.drop_column("exercise", "user_theory_card_id")
    op.drop_table("course_catalog_failure")
    op.drop_table("user_course")
    op.drop_table("user_theory_card")
    op.drop_table("theory_question")
    op.drop_table("theory_card")
