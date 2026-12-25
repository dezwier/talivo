"""A learning language can order a level's cards itself, so its packs (A1.1, A1.2, ...) hold other
cards than the shared packs (services/pack_view.py). Japanese A1 is the first: 32 of its words are
corrected, then all 1,000 cards get their place (app/data, services/pack_order_load.py).

Revision ID: 235_pack_language_order
Revises: 234_answer_streak
"""

import sqlalchemy as sa

from alembic import op

revision = "235_pack_language_order"
down_revision = "234_answer_streak"
branch_labels = None
depends_on = None

LANGUAGE = "jp"
BAND = "A1"


def load(bind) -> None:
    """The Japanese A1 corrections, then its order; says what it did and what it left alone."""
    from app.services.pack_order_load import apply_corrections, apply_order, read_csv

    corrected, left = apply_corrections(bind, LANGUAGE, read_csv(f"lemma_corrections/{LANGUAGE}_{BAND}.csv"))
    placed, missing = apply_order(bind, LANGUAGE, BAND, read_csv(f"pack_orders/{LANGUAGE}_{BAND}.csv"))
    print(f"235: {LANGUAGE} {BAND}: {corrected} words corrected, {placed} cards placed")
    for line in left + missing:
        print(f"235: {line}")


def upgrade() -> None:
    op.add_column("lemma", sa.Column("pack_place", sa.Integer(), nullable=True))
    op.create_index("ix_lemma_language_pack_place", "lemma", ["language_code", "pack_place"])
    op.create_table(
        "pack_language_order",
        sa.Column("language_code", sa.String(length=2), sa.ForeignKey("languages.code"), primary_key=True),
        sa.Column("topic_id", sa.Integer(), sa.ForeignKey("topic.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("band", sa.String(length=4), nullable=False),
        sa.Column("first_place", sa.Integer(), nullable=False),
        sa.Column("is_last", sa.Boolean(), nullable=False, server_default=sa.false()),
    )
    load(op.get_bind())


def downgrade() -> None:
    # The corrected words stay: they were mistakes.
    op.drop_table("pack_language_order")
    op.drop_index("ix_lemma_language_pack_place", table_name="lemma")
    op.drop_column("lemma", "pack_place")
