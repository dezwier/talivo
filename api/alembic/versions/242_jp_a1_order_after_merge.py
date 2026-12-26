"""Japanese A1 order redone after the catalogue merge (migration 240): the seven cards that came
up from A2 (甘い, 新鮮, 辛い, ジャム, 牛肉, レモン, 料理) get a place among related words instead
of the end of the level. Two corrections of migration 235 that a later regeneration of the
cards undid are applied again (たくさん for "a lot", もらう for "get"), and the description of
料理 ("dish") is corrected.

Revision ID: 242_jp_a1_order_after_merge
Revises: 241_lt_a1_order_after_merge
"""

from alembic import op

revision = "242_jp_a1_order_after_merge"
down_revision = "241_lt_a1_order_after_merge"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.pack_order_load import apply_corrections, apply_order, read_csv

    changed, _ = apply_corrections(bind, "jp", read_csv("lemma_corrections/jp_A1_after_merge.csv"))
    placed, notes = apply_order(bind, "jp", "A1", read_csv("pack_orders/jp_A1_v2.csv"))
    print(f"242: {changed} lemmas corrected, {placed} cards placed, {len(notes)} cards without a Japanese word")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # the earlier order is migration 235's file
