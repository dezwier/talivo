"""A word lemma's second form: lemma_word.variant_kind and lemma_word.variant_text.

Some meanings need two words in the target language: a female form (mokytojas / mokytoja),
the completed verb of an aspect pair (daryti / padaryti), the formal pronoun (tu / jūs) or the
by-vehicle verb of motion (eiti / važiuoti). The headword keeps the first form; the second is
stored here with its kind, which the app labels in the user's language.

Revision ID: 194_lemma_word_variant
Revises: 193_notification_export
"""

import sqlalchemy as sa

from alembic import op

revision = "194_lemma_word_variant"
down_revision = "193_notification_export"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("lemma_word", sa.Column("variant_kind", sa.String(length=16), nullable=True))
    op.add_column("lemma_word", sa.Column("variant_text", sa.Text(), nullable=True))


def downgrade() -> None:
    op.drop_column("lemma_word", "variant_text")
    op.drop_column("lemma_word", "variant_kind")
