"""Backfill exercise.user_lemma_script_id from legacy user_lemma_id.

Revision ID: 115_backfill_exercise_uls
Revises: 114_user_lemma_script_progress
Create Date: 2026-04-14
"""

from alembic import op


revision = "115_backfill_exercise_uls"
down_revision = "114_user_lemma_script_progress"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        """
        INSERT INTO user_lemma_script (
            user_id,
            lemma_id,
            script_id,
            created_time,
            last_review_time,
            leitner_bin,
            next_review_at,
            graduated_at
        )
        SELECT
            ul.user_id,
            ul.lemma_id,
            ls.script_id,
            ul.created_time,
            ul.last_review_time,
            ul.leitner_bin,
            ul.next_review_at,
            ul.graduated_at
        FROM user_lemma ul
        JOIN lemma l
          ON l.id = ul.lemma_id
        JOIN language_script ls
          ON ls.language_code = l.language_code
         AND ls.is_default = TRUE
        ON CONFLICT (user_id, lemma_id, script_id) DO NOTHING
        """
    )
    op.execute(
        """
        UPDATE exercise e
        SET user_lemma_script_id = uls.id
        FROM user_lemma ul
        JOIN lemma l
          ON l.id = ul.lemma_id
        JOIN language_script ls
          ON ls.language_code = l.language_code
         AND ls.is_default = TRUE
        JOIN user_lemma_script uls
          ON uls.user_id = ul.user_id
         AND uls.lemma_id = ul.lemma_id
         AND uls.script_id = ls.script_id
        WHERE e.user_lemma_id = ul.id
          AND e.user_lemma_script_id IS NULL
        """
    )


def downgrade() -> None:
    op.execute(
        """
        UPDATE exercise
        SET user_lemma_script_id = NULL
        WHERE user_lemma_id IS NOT NULL
        """
    )
