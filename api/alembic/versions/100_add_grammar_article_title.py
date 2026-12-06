"""Add `title` to grammar_article.

`grammar_article.title` is the translated feature title in the article language
(language N), used as a short heading in the learning app.
"""

import sqlalchemy as sa

from alembic import op

revision = "100_add_grammar_article_title"
down_revision = "098_catalog_lemma_to_tag"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Add as NOT NULL with a placeholder so the migration succeeds even when
    # `grammar_article` already contains rows.
    op.add_column(
        "grammar_article",
        sa.Column(
            "title",
            sa.Text(),
            nullable=False,
            server_default=sa.text("''"),
        ),
    )  # pylint: disable=no-member

    # Existing rows keep the placeholder; new rows can write real values.
    op.alter_column("grammar_article", "title", server_default=None)  # pylint: disable=no-member


def downgrade() -> None:
    op.drop_column("grammar_article", "title")  # pylint: disable=no-member

