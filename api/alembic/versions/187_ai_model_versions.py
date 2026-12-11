"""AI content keeps one version per model: grammar breakdowns, and the user's model picks.

grammar_breakdown gets model (existing rows: gpt-5-mini, the model that made them) and
created_at; one breakdown per lemma, explanation language and model. user gets
ai_text_model and ai_image_model (null: the newest model).

Revision ID: 187_ai_model_versions
Revises: 186_drop_levels
"""

import sqlalchemy as sa

from alembic import op

revision = "187_ai_model_versions"
down_revision = "186_drop_levels"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("user", sa.Column("ai_text_model", sa.String(length=64), nullable=True))
    op.add_column("user", sa.Column("ai_image_model", sa.String(length=64), nullable=True))

    op.add_column(
        "grammar_breakdown",
        sa.Column("model", sa.String(length=64), nullable=False, server_default="gpt-5-mini"),
    )
    op.add_column(
        "grammar_breakdown",
        sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
    )
    op.drop_constraint("uq_grammar_breakdown_lemma_explanation_lang", "grammar_breakdown", type_="unique")
    op.create_unique_constraint(
        "uq_grammar_breakdown_lemma_lang_model",
        "grammar_breakdown",
        ["lemma_id", "explanation_language_code", "model"],
    )


def downgrade() -> None:
    # Keep each lemma and language's newest version only.
    op.execute(
        """
        DELETE FROM grammar_breakdown g USING grammar_breakdown newer
        WHERE g.lemma_id = newer.lemma_id
          AND g.explanation_language_code = newer.explanation_language_code
          AND (g.created_at, g.id) < (newer.created_at, newer.id)
        """
    )
    op.drop_constraint("uq_grammar_breakdown_lemma_lang_model", "grammar_breakdown", type_="unique")
    op.create_unique_constraint(
        "uq_grammar_breakdown_lemma_explanation_lang",
        "grammar_breakdown",
        ["lemma_id", "explanation_language_code"],
    )
    op.drop_column("grammar_breakdown", "created_at")
    op.drop_column("grammar_breakdown", "model")
    op.drop_column("user", "ai_image_model")
    op.drop_column("user", "ai_text_model")
