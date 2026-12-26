"""Stare in piedi (Italian A1) gets its example sentence. Migration 243 could not write it:
the lemma had no word-details row to hold an example, and the loader only updated existing rows.

Revision ID: 245_it_a1_missing_example
Revises: 244_it_a1_audio_removals
"""

from alembic import op

revision = "245_it_a1_missing_example"
down_revision = "244_it_a1_audio_removals"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.pack_order_load import apply_corrections, read_csv

    changed, notes = apply_corrections(bind, "it", read_csv("lemma_corrections/it_A1_example.csv"))
    print(f"245: {changed} lemmas corrected")
    for note in notes:
        print(f"245: {note}")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # the example stays
