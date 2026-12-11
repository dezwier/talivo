"""Grammar articles and their quizzes keep one version per AI text model.

New table grammar_article (grammar_catalog_id, model, title, article_description, text,
quiz_weight, created_at), one row per catalog row and model. Every catalog row with article
text gets a row under the model that wrote it (grammar_catalog.article_model, else
gpt-5-mini), with its current title, description, text and quiz weight.

grammar_question.llm_model: the article version (text model) a question set belongs to,
backfilled from the catalog row's article_model (else gpt-5-mini). Slugs are unique per
catalog row and model now, so a second model's set can reuse them. User answers keep
pointing at their questions.

The grammar_catalog article columns stay, as the mirror of the newest version.

The downgrade drops the table and the column and restores the (catalog, slug) unique
constraint; it fails when two models' question sets of one row share a slug (delete the
older set first then).

Revision ID: 190_grammar_article_versions
Revises: 189_lemma_versions
"""

import sqlalchemy as sa

from alembic import op

revision = "190_grammar_article_versions"
down_revision = "189_lemma_versions"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "grammar_article",
        sa.Column(
            "grammar_catalog_id",
            sa.Integer(),
            sa.ForeignKey("grammar_catalog.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("model", sa.String(length=128), primary_key=True),
        sa.Column("title", sa.String(), nullable=False),
        sa.Column("article_description", sa.String(), nullable=False),
        sa.Column("text", sa.String(), nullable=False),
        sa.Column("quiz_weight", sa.String(length=16), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
    )
    op.execute(
        """
        INSERT INTO grammar_article
            (grammar_catalog_id, model, title, article_description, text, quiz_weight, created_at)
        SELECT
            c.id,
            COALESCE(NULLIF(btrim(c.article_model), ''), 'gpt-5-mini'),
            COALESCE(c.title, ''),
            COALESCE(c.article_description, ''),
            c.text,
            c.quiz_weight,
            COALESCE(c.article_time_inserted, c.time_inserted, now())
        FROM grammar_catalog c
        WHERE btrim(COALESCE(c.text, '')) <> ''
        """
    )
    op.add_column(
        "grammar_question",
        sa.Column("llm_model", sa.String(length=128), nullable=False, server_default="gpt-5-mini"),
    )
    op.execute(
        """
        UPDATE grammar_question q
        SET llm_model = COALESCE(NULLIF(btrim(c.article_model), ''), 'gpt-5-mini')
        FROM grammar_catalog c
        WHERE c.id = q.grammar_catalog_id
        """
    )
    op.alter_column("grammar_question", "llm_model", server_default=None)
    op.drop_constraint("uq_grammar_question_catalog_slug", "grammar_question", type_="unique")
    op.create_unique_constraint(
        "uq_grammar_question_catalog_model_slug",
        "grammar_question",
        ["grammar_catalog_id", "llm_model", "slug"],
    )


def downgrade() -> None:
    op.drop_constraint("uq_grammar_question_catalog_model_slug", "grammar_question", type_="unique")
    op.create_unique_constraint(
        "uq_grammar_question_catalog_slug", "grammar_question", ["grammar_catalog_id", "slug"]
    )
    op.drop_column("grammar_question", "llm_model")
    op.drop_table("grammar_article")
