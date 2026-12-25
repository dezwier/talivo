"""Quality control of the Lithuanian A1 lemmas (.claude/skills/lemma-quality-control): 207 cards.
Twenty get another word (Vargšas -> Neturtingas for "poor", Aš -> Mane for "me"); the others keep
their word and get a corrected pronunciation (mostly the stress on the wrong syllable),
description or example. The file is app/data/lemma_corrections/lt_A1.csv.

Revision ID: 237_lt_a1_corrections
Revises: 236_jp_a1_corrections_as_shown
"""

from alembic import op

revision = "237_lt_a1_corrections"
down_revision = "236_jp_a1_corrections_as_shown"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.pack_order_load import apply_corrections, read_csv

    corrected, left = apply_corrections(bind, "lt", read_csv("lemma_corrections/lt_A1.csv"))
    print(f"237: lt A1: {corrected} lemmas corrected")
    for line in left:
        print(f"237: {line}")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # the corrected lemmas stay
