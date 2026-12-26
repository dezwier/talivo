"""Lithuanian A1 order redone after the catalogue merge (migration 240): the seven cards that
came up from A2 (Saldus, Šviežias, Aštrus, Uogienė, Jautiena, Citrina, Patiekalas) get a place
among related words instead of the end of the level, and Geresnis ("better") is ordered as its
own word. Four of the new cards get a corrected IPA (quality control of the new cards).

Revision ID: 241_lt_a1_order_after_merge
Revises: 240_merge_duplicate_concepts
"""

from alembic import op

revision = "241_lt_a1_order_after_merge"
down_revision = "240_merge_duplicate_concepts"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.pack_order_load import apply_corrections, apply_order, read_csv

    changed, _ = apply_corrections(bind, "lt", read_csv("lemma_corrections/lt_A1_new_cards.csv"))
    placed, notes = apply_order(bind, "lt", "A1", read_csv("pack_orders/lt_A1_v2.csv"))
    print(f"241: {changed} lemmas corrected, {placed} cards placed")
    for note in notes:
        print(f"241: {note}")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # the earlier order is migration 238's file
