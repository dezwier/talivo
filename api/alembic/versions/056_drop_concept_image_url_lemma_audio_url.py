"""Drop concept.image_url and lemma.audio_url (paths generated on the fly from id + extension)

Revision ID: 056_drop_concept_image_lemma_audio_url
Revises: 055_drop_lemma_legacy
Create Date: 2025-02-15

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '056_drop_image_audio_url'
down_revision = '055_drop_lemma_legacy'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_column('concept', 'image_url')
    op.drop_column('lemma', 'audio_url')


def downgrade() -> None:
    op.add_column('concept', sa.Column('image_url', sa.String(), nullable=True))
    op.add_column('lemma', sa.Column('audio_url', sa.String(), nullable=True))
