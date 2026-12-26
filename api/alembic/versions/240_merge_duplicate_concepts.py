"""The vocab catalogue held the same meaning twice in 41 places (28 with the same word, 13 a
short form or spelling such as photo / photograph). Each pair becomes one card
(app/services/concept_merge.py; the list is app/data/concept_merges/catalogue_2026_12_26.csv),
and the packs are filled to 100 again, each level taking its last cards from the next.

Two English cards showed another word than their concept ("Ill" on sick, "Good" on better);
they are corrected, and the Lithuanian card of "better" gets back the word (Geresnis) that the
A1 quality control had changed to match the wrong English card.

Revision ID: 240_merge_duplicate_concepts
Revises: 239_a1_audio_removals
"""

from alembic import op

revision = "240_merge_duplicate_concepts"
down_revision = "239_a1_audio_removals"
branch_labels = None
depends_on = None


def load(bind) -> None:
    from app.services.concept_merge import merge_concepts, refill_packs, renumber_language_orders
    from app.services.pack_order_load import apply_corrections, read_csv

    english, _ = apply_corrections(bind, "en", read_csv("lemma_corrections/en_A1_wrong_word.csv"))
    restored, _ = apply_corrections(bind, "lt", read_csv("lemma_corrections/lt_A1_restore.csv"))
    merged = merge_concepts(bind, read_csv("concept_merges/catalogue_2026_12_26.csv"))
    moved = refill_packs(bind) if merged else 0
    levels = renumber_language_orders(bind) if merged else 0
    print(f"240: {merged} pairs merged, {moved} cards changed pack, {levels} language orders renumbered, "
          f"{english} English and {restored} Lithuanian cards corrected")


def upgrade() -> None:
    load(op.get_bind())


def downgrade() -> None:
    pass  # a merged card is not made again
