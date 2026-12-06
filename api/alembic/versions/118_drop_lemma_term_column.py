"""Drop legacy lemma.term column.

Revision ID: 118_drop_lemma_term_column
Revises: 118_drop_legacy_user_lemma
Create Date: 2026-04-15
"""

import sqlalchemy as sa

from alembic import op

# pylint: disable=no-member

# revision identifiers, used by Alembic.
revision = "118_drop_lemma_term_column"
down_revision = "118_drop_legacy_user_lemma"
branch_labels = None
depends_on = None


def upgrade() -> None:
    connection = op.get_bind()

    # Legacy uniqueness/indexes that depended on lemma.term.
    connection.execute(sa.text("DROP INDEX IF EXISTS uq_lemma_concept_language_term_ci"))
    connection.execute(sa.text("DROP INDEX IF EXISTS uq_lemma_concept_language_term"))

    # Drop the legacy denormalized text column now that default script text is canonical.
    connection.execute(sa.text("ALTER TABLE lemma DROP COLUMN IF EXISTS term"))


def downgrade() -> None:
    connection = op.get_bind()

    # Re-introduce legacy column and repopulate from each lemma's default script text.
    connection.execute(sa.text("ALTER TABLE lemma ADD COLUMN IF NOT EXISTS term VARCHAR"))
    connection.execute(
        sa.text(
            """
            UPDATE lemma
            SET term = ls.text
            FROM lemma_script AS ls
            JOIN language_script AS langs
              ON langs.script_id = ls.script_id
             AND langs.language_code = lemma.language_code
             AND langs.is_default = TRUE
            WHERE ls.lemma_id = lemma.id
              AND ls.text IS NOT NULL
              AND BTRIM(ls.text) <> ''
            """
        )
    )
    connection.execute(sa.text("UPDATE lemma SET term = '' WHERE term IS NULL"))
    connection.execute(sa.text("ALTER TABLE lemma ALTER COLUMN term SET NOT NULL"))

    connection.execute(
        sa.text(
            """
            CREATE UNIQUE INDEX IF NOT EXISTS uq_lemma_concept_language_term_ci
            ON lemma (concept_id, language_code, LOWER(TRIM(term)))
            """
        )
    )
