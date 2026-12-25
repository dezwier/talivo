"""The Japanese A1 corrections of migration 235, for the cards it left alone: their lemma's own
text is an older word, and learners see the newest model's version of it (ディナー over 夕食). The
corrections now name the word shown (services/pack_order_load.py). The order is not touched.

Revision ID: 236_jp_a1_corrections_as_shown
Revises: 235_pack_language_order
"""

from alembic import op

revision = "236_jp_a1_corrections_as_shown"
down_revision = "235_pack_language_order"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.pack_order_load import apply_corrections, read_csv

    corrected, left = apply_corrections(bind, "jp", read_csv("lemma_corrections/jp_A1.csv"))
    print(f"236: jp A1: {corrected} more words corrected")
    for line in left:
        print(f"236: {line}")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # the corrected words stay
