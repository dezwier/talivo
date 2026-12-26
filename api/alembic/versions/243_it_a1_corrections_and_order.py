"""Italian A1: quality control of the lemmas (70 cards corrected, 10 of them with a new word)
and Italian's own order of the level's 1,000 cards.

Revision ID: 243_it_a1_corrections_and_order
Revises: 242_jp_a1_order_after_merge
"""

from alembic import op

revision = "243_it_a1_corrections_and_order"
down_revision = "242_jp_a1_order_after_merge"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.pack_order_load import apply_corrections, apply_order, read_csv

    changed, skipped = apply_corrections(bind, "it", read_csv("lemma_corrections/it_A1.csv"))
    placed, notes = apply_order(bind, "it", "A1", read_csv("pack_orders/it_A1.csv"))
    print(f"243: {changed} lemmas corrected, {placed} cards placed")
    for note in list(skipped) + list(notes):
        print(f"243: {note}")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # without the order Italian follows the shared order again; corrections stay
