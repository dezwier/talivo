"""Add concept.image_mtime and lemma.audio_mtime for R2 media index.

Revision ID: 154_media_mtime
Revises: 153_lemma_concept_lang_idx
Create Date: 2026-08-14
"""

import sqlalchemy as sa

from alembic import op

revision = "154_media_mtime"
down_revision = "153_lemma_concept_lang_idx"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("concept", sa.Column("image_mtime", sa.Integer(), nullable=True))
    op.add_column("lemma", sa.Column("audio_mtime", sa.Integer(), nullable=True))


def downgrade() -> None:
    op.drop_column("lemma", "audio_mtime")
    op.drop_column("concept", "image_mtime")
