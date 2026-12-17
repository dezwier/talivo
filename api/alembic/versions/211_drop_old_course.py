"""Drop the old Course: its grammar_* and user_grammar* tables and its three job settings.

The Course is theory cards (208_theory_cards). The old one (grammar catalogs, articles, their
questions, lemma tags, and each user's progress and reading time) has had no routes or jobs since
then, and nothing reads its tables any more. Its rows in lfd_cron_settings (grammar_catalog,
grammar_articles, grammar_article_quiz) go too.

No downgrade: the tables come back empty only from an older baseline, and their rows only from a
backup taken before this ran.

Revision ID: 211_drop_old_course
Revises: 210_example_audio
"""

from alembic import op

revision = "211_drop_old_course"
down_revision = "210_example_audio"
branch_labels = None
depends_on = None

# Referencing tables before the ones they point at.
TABLES = (
    "user_grammar_question",
    "user_grammar_read_event",
    "user_grammar_catalog",
    "user_grammar",
    "grammar_question",
    "grammar_article",
    "grammar_tag",
    "grammar_catalog",
)
OLD_JOBS = ("grammar_catalog", "grammar_articles", "grammar_article_quiz")


def upgrade() -> None:
    for table in TABLES:
        op.execute(f"DROP TABLE IF EXISTS {table}")
    listed = ", ".join(f"'{job}'" for job in OLD_JOBS)
    op.execute(f"DELETE FROM lfd_cron_settings WHERE job_id IN ({listed})")


def downgrade() -> None:
    raise NotImplementedError("211_drop_old_course dropped the old Course's data; restore it from a backup")
