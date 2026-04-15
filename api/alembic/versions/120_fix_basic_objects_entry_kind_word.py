"""Backfill Basic Objects lemmas to entry_kind=word.

Revision ID: 120_fix_basic_objects_word
Revises: 119_lemma_entry_kind_word
Create Date: 2026-04-15
"""

from alembic import op

# pylint: disable=no-member

revision = "120_fix_basic_objects_word"
down_revision = "119_lemma_entry_kind_word"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        """
        UPDATE lemma AS l
        SET entry_kind = 'word'
        WHERE EXISTS (
            SELECT 1
            FROM concept_topic ct
            JOIN topic t ON t.id = ct.topic_id
            WHERE ct.concept_id = l.concept_id
              AND lower(trim(t.name)) = lower('Basic Objects')
        )
        """
    )


def downgrade() -> None:
    op.execute(
        """
        UPDATE lemma AS l
        SET entry_kind = 'sentence'
        WHERE EXISTS (
            SELECT 1
            FROM concept_topic ct
            JOIN topic t ON t.id = ct.topic_id
            WHERE ct.concept_id = l.concept_id
              AND lower(trim(t.name)) = lower('Basic Objects')
        )
        """
    )
