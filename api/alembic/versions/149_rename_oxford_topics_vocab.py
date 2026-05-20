"""Rename Oxford topic titles and descriptions to Vocab.

Revision ID: 149_oxford_to_vocab
Revises: 148_concept_user_null
Create Date: 2026-05-20
"""

from alembic import op

revision = "149_oxford_to_vocab"
down_revision = "148_concept_user_null"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        """
        UPDATE topic
        SET name = REPLACE(name, 'Oxford', 'Vocab')
        WHERE name LIKE 'Oxford%'
        """
    )
    op.execute(
        """
        UPDATE topic
        SET description = REPLACE(description, 'Oxford', 'Vocab')
        WHERE description LIKE '%Oxford%'
        """
    )


def downgrade() -> None:
    op.execute(
        """
        UPDATE topic
        SET name = REPLACE(name, 'Vocab', 'Oxford')
        WHERE name LIKE 'Vocab %'
          AND name NOT LIKE 'Vocab - %'
        """
    )
    op.execute(
        """
        UPDATE topic
        SET description = REPLACE(description, 'Vocab', 'Oxford')
        WHERE description LIKE '%Vocab learner vocabulary%'
        """
    )
