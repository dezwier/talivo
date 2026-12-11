"""Concept images keep one version per AI image model.

New table concept_image (concept_id, model, asset_path, mtime, created_at), one row per concept
and model. Every concept with an image (image_mtime set) gets a gpt-5-mini row for the image it
has, at its existing path /assets/{id}.webp. concept.image_mtime stays: the newest version's
mtime ("has an image" and the default cache-buster).

The downgrade drops the table; files of newer versions stay in the bucket, unreferenced.

Revision ID: 188_concept_image_versions
Revises: 187_ai_model_versions
"""

import sqlalchemy as sa

from alembic import op

revision = "188_concept_image_versions"
down_revision = "187_ai_model_versions"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "concept_image",
        sa.Column(
            "concept_id",
            sa.Integer(),
            sa.ForeignKey("concept.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("model", sa.String(length=64), primary_key=True),
        sa.Column("asset_path", sa.String(length=255), nullable=False),
        sa.Column("mtime", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
    )
    op.execute(
        """
        INSERT INTO concept_image (concept_id, model, asset_path, mtime, created_at)
        SELECT id, 'gpt-5-mini', '/assets/' || id || '.webp', image_mtime, now()
        FROM concept
        WHERE image_mtime IS NOT NULL
        """
    )


def downgrade() -> None:
    op.drop_table("concept_image")
