"""Backfill CEFR vocab topic lemmas to entry_kind=word.

Revision ID: 161_cefr_lemmas_word
Revises: 160_ai_conversation
Create Date: 2026-08-19

Topics named like ``Vocab A1 - Nouns`` or ``A2 words`` (A1–C2) with
``topic.word_type = words``. Default lemma.entry_kind is sentence, which
made those cards show up under the sentences type filter.
"""

from alembic import op

# pylint: disable=no-member

revision = "161_cefr_lemmas_word"
down_revision = "160_ai_conversation"
branch_labels = None
depends_on = None

# Vocab A1 - Nouns, A2 words, B1, …
_CEFR_WORD_TOPIC = """
    EXISTS (
        SELECT 1
        FROM concept_topic ct
        JOIN topic t ON t.id = ct.topic_id
        WHERE ct.concept_id = l.concept_id
          AND t.word_type = 'words'
          AND t.name ~* '^(Vocab )?(A1|A2|B1|B2|C1|C2)([^A-Za-z0-9]|$)'
    )
"""


def upgrade() -> None:
    op.execute(
        f"""
        UPDATE lemma AS l
        SET entry_kind = 'word'
        WHERE {_CEFR_WORD_TOPIC}
        """
    )


def downgrade() -> None:
    op.execute(
        f"""
        UPDATE lemma AS l
        SET entry_kind = 'sentence'
        WHERE {_CEFR_WORD_TOPIC}
        """
    )
