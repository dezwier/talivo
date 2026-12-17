"""The old Course's last rows: two more job settings (grammar_import, grammar_tag_lemmas) and any
queued or running job of its removed kind (grammar_practice_quiz), which no worker takes any more.

Revision ID: 212_old_course_leftovers
Revises: 211_drop_old_course
"""

from alembic import op

revision = "212_old_course_leftovers"
down_revision = "211_drop_old_course"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("DELETE FROM lfd_cron_settings WHERE job_id IN ('grammar_import', 'grammar_tag_lemmas')")
    op.execute("DELETE FROM lfd_jobs WHERE kind = 'grammar_practice_quiz' AND status IN ('pending', 'running')")


def downgrade() -> None:
    pass  # the rows were dead: nothing reads them
