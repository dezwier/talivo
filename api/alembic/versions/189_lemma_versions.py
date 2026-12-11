"""Lemma content keeps one version per AI text model.

New table lemma_version (lemma_id, model, content, created_at), one row per lemma and model;
content is JSON text with the AI-generated fields (ipa, description, entry_kind,
scripts {script_id: text}, word {pos, gender, article, example_sentence} or null).
Every LLM-made lemma (source 'llm') gets a gpt-5-mini row holding its current canonical
content, in one INSERT ... SELECT (lemma_script is aggregated once, grouped by lemma).
The lemma, lemma_script and lemma_word rows stay the canonical content.

The downgrade drops the table.

Revision ID: 189_lemma_versions
Revises: 188_concept_image_versions
"""

import sqlalchemy as sa

from alembic import op

revision = "189_lemma_versions"
down_revision = "188_concept_image_versions"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "lemma_version",
        sa.Column(
            "lemma_id",
            sa.Integer(),
            sa.ForeignKey("lemma.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("model", sa.String(length=64), primary_key=True),
        sa.Column("content", sa.Text(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
    )
    op.execute(
        """
        INSERT INTO lemma_version (lemma_id, model, content, created_at)
        SELECT
            l.id,
            'gpt-5-mini',
            json_build_object(
                'ipa', l.ipa,
                'description', l.description,
                'entry_kind', l.entry_kind,
                'scripts', COALESCE(s.scripts, '{}'::json),
                'word', CASE WHEN w.lemma_id IS NULL THEN NULL ELSE json_build_object(
                    'pos', w.pos,
                    'gender', w.gender::text,
                    'article', w.article,
                    'example_sentence', w.example_sentence
                ) END
            )::text,
            COALESCE(l.updated_at, l.created_at, now())
        FROM lemma l
        LEFT JOIN (
            SELECT lemma_id, json_object_agg(script_id::text, text) AS scripts
            FROM lemma_script
            GROUP BY lemma_id
        ) s ON s.lemma_id = l.id
        LEFT JOIN lemma_word w ON w.lemma_id = l.id
        WHERE l.source = 'llm'
        """
    )


def downgrade() -> None:
    op.drop_table("lemma_version")
