"""Merge Alembic heads for grammar_article title + grammar_catalog step.

Alembic was left with two independent heads:
- 099_add_step_to_grammar_catalog
- 100_add_grammar_article_title

Some deploy environments run `alembic upgrade head` which fails when `head`
is ambiguous. This merge revision makes the migration graph linear again.
"""

from alembic import op

# Keep this revision id <= 32 chars (matches alembic_version.version_num column length).
revision = "101_merge_article_step"
down_revision = ("099_add_step_to_grammar_catalog", "100_add_grammar_article_title")
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Merge revision: no schema change required.
    pass


def downgrade() -> None:
    # Keeping downgrade as a no-op, since this is an Alembic history merge.
    pass

