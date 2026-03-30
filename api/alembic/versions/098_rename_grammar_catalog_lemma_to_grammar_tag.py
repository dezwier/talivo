"""Rename grammar_catalog_lemma table to grammar_tag.

The database schema is expected to run at revision `097_grammar_article_catalog_fk`
already, but depending on when this repo change was applied, the actual table
rename may not have happened yet.

This migration renames the table (and optionally renames constraints/indexes
to match the new table name) while being defensive about already-updated
schemas.
"""

from alembic import op

revision = "098_catalog_lemma_to_tag"
down_revision = "097_grammar_article_catalog_fk"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(  # pylint: disable=no-member
        """
DO $$
BEGIN
  -- Rename table if needed
  IF to_regclass('public.grammar_tag') IS NULL
     AND to_regclass('public.grammar_catalog_lemma') IS NOT NULL THEN
    EXECUTE 'ALTER TABLE public.grammar_catalog_lemma RENAME TO grammar_tag';
  END IF;

  -- Rename index if needed
  IF to_regclass('public.ix_grammar_tag_lemma_id') IS NULL
     AND to_regclass('public.ix_grammar_catalog_lemma_lemma_id') IS NOT NULL THEN
    EXECUTE 'ALTER INDEX public.ix_grammar_catalog_lemma_lemma_id RENAME TO ix_grammar_tag_lemma_id';
  END IF;

  -- Rename constraints (if they exist with the old names)
  IF to_regclass('public.grammar_tag') IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = to_regclass('public.grammar_tag')
        AND conname = 'grammar_catalog_lemma_pkey'
    ) THEN
      EXECUTE 'ALTER TABLE public.grammar_tag RENAME CONSTRAINT grammar_catalog_lemma_pkey TO grammar_tag_pkey';
    END IF;

    IF EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = to_regclass('public.grammar_tag')
        AND conname = 'grammar_catalog_lemma_grammar_catalog_id_fkey'
    ) THEN
      EXECUTE 'ALTER TABLE public.grammar_tag RENAME CONSTRAINT grammar_catalog_lemma_grammar_catalog_id_fkey TO grammar_tag_grammar_catalog_id_fkey';
    END IF;

    IF EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = to_regclass('public.grammar_tag')
        AND conname = 'grammar_catalog_lemma_lemma_id_fkey'
    ) THEN
      EXECUTE 'ALTER TABLE public.grammar_tag RENAME CONSTRAINT grammar_catalog_lemma_lemma_id_fkey TO grammar_tag_lemma_id_fkey';
    END IF;

    IF EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = to_regclass('public.grammar_tag')
        AND conname = 'ck_grammar_catalog_lemma_confidence_score'
    ) THEN
      EXECUTE 'ALTER TABLE public.grammar_tag RENAME CONSTRAINT ck_grammar_catalog_lemma_confidence_score TO ck_grammar_tag_confidence_score';
    END IF;
  END IF;
END $$;
"""
    )


def downgrade() -> None:
    op.execute(  # pylint: disable=no-member
        """
DO $$
BEGIN
  -- Rename table back if needed
  IF to_regclass('public.grammar_catalog_lemma') IS NULL
     AND to_regclass('public.grammar_tag') IS NOT NULL THEN
    EXECUTE 'ALTER TABLE public.grammar_tag RENAME TO grammar_catalog_lemma';
  END IF;

  -- Rename index if needed
  IF to_regclass('public.ix_grammar_catalog_lemma_lemma_id') IS NULL
     AND to_regclass('public.ix_grammar_tag_lemma_id') IS NOT NULL THEN
    EXECUTE 'ALTER INDEX public.ix_grammar_tag_lemma_id RENAME TO ix_grammar_catalog_lemma_lemma_id';
  END IF;

  -- Rename constraints (if they exist with the old names)
  IF to_regclass('public.grammar_catalog_lemma') IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = to_regclass('public.grammar_catalog_lemma')
        AND conname = 'grammar_tag_pkey'
    ) THEN
      EXECUTE 'ALTER TABLE public.grammar_catalog_lemma RENAME CONSTRAINT grammar_tag_pkey TO grammar_catalog_lemma_pkey';
    END IF;

    IF EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = to_regclass('public.grammar_catalog_lemma')
        AND conname = 'grammar_tag_grammar_catalog_id_fkey'
    ) THEN
      EXECUTE 'ALTER TABLE public.grammar_catalog_lemma RENAME CONSTRAINT grammar_tag_grammar_catalog_id_fkey TO grammar_catalog_lemma_grammar_catalog_id_fkey';
    END IF;

    IF EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = to_regclass('public.grammar_catalog_lemma')
        AND conname = 'grammar_tag_lemma_id_fkey'
    ) THEN
      EXECUTE 'ALTER TABLE public.grammar_catalog_lemma RENAME CONSTRAINT grammar_tag_lemma_id_fkey TO grammar_catalog_lemma_lemma_id_fkey';
    END IF;

    IF EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = to_regclass('public.grammar_catalog_lemma')
        AND conname = 'ck_grammar_tag_confidence_score'
    ) THEN
      EXECUTE 'ALTER TABLE public.grammar_catalog_lemma RENAME CONSTRAINT ck_grammar_tag_confidence_score TO ck_grammar_catalog_lemma_confidence_score';
    END IF;
  END IF;
END $$;
"""
    )

