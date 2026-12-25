"""Lithuanian A1 gets its own word order (.claude/skills/language-pack-order): 1,000 cards placed
from app/data/pack_orders/lt_A1.csv, made for the words as migration 237 corrected them.

Revision ID: 238_lt_a1_pack_order
Revises: 237_lt_a1_corrections
"""

from alembic import op

revision = "238_lt_a1_pack_order"
down_revision = "237_lt_a1_corrections"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.pack_order_load import apply_order, read_csv

    placed, missing = apply_order(bind, "lt", "A1", read_csv("pack_orders/lt_A1.csv"))
    print(f"238: lt A1: {placed} cards placed")
    for line in missing:
        print(f"238: {line}")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    bind = op.get_bind()
    bind.exec_driver_sql("UPDATE lemma SET pack_place = NULL WHERE language_code = 'lt'")
    bind.exec_driver_sql("DELETE FROM pack_language_order WHERE language_code = 'lt'")
