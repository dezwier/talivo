"""Symbol cards: script characters (kana and the like) learned as cards with Leitner bins.

The symbols come from files (app/services/symbol_service/content/), so only a user's deck is a
table (user_symbol_card, keyed by language and the symbol's key in its file). Exercises point at
a deck entry, as they do for theory cards.

Revision ID: 229_symbol_cards
Revises: 228_split_words_and_sentences
"""

import sqlalchemy as sa

from alembic import op

revision = "229_symbol_cards"
down_revision = "228_split_words_and_sentences"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "user_symbol_card",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False),
        sa.Column("language_code", sa.String(length=2), sa.ForeignKey("languages.code"), nullable=False),
        sa.Column("symbol_key", sa.String(length=64), nullable=False),
        sa.Column("created_time", sa.DateTime(), nullable=False),
        sa.Column("last_review_time", sa.DateTime(), nullable=True),
        sa.Column("leitner_bin", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("next_review_at", sa.DateTime(), nullable=True),
        sa.Column("graduated_at", sa.DateTime(), nullable=True),
        sa.UniqueConstraint("user_id", "language_code", "symbol_key", name="uq_user_symbol_card"),
    )
    op.create_index("ix_user_symbol_card_user_id", "user_symbol_card", ["user_id"])
    op.create_index("ix_user_symbol_card_language_code", "user_symbol_card", ["language_code"])
    op.create_index("ix_user_symbol_card_next_review_at", "user_symbol_card", ["next_review_at"])

    op.add_column("exercise", sa.Column("user_symbol_card_id", sa.Integer(), nullable=True))
    op.create_foreign_key(
        "fk_exercise_user_symbol_card", "exercise", "user_symbol_card", ["user_symbol_card_id"], ["id"]
    )
    op.create_index("ix_exercise_user_symbol_card_id", "exercise", ["user_symbol_card_id"])


def downgrade() -> None:
    op.drop_index("ix_exercise_user_symbol_card_id", table_name="exercise")
    op.drop_constraint("fk_exercise_user_symbol_card", "exercise", type_="foreignkey")
    op.drop_column("exercise", "user_symbol_card_id")
    op.drop_table("user_symbol_card")
