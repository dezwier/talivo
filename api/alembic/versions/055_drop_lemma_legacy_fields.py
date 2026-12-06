"""Drop legacy lemma fields (gender, article, plural_form, verb_type, auxiliary_verb, register)

Revision ID: 055_drop_lemma_legacy
Revises: 054_topic_user_id_icon_unique
Create Date: 2025-02-14

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '055_drop_lemma_legacy'
down_revision = '054_topic_user_id_icon_unique'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_column('lemma', 'gender')
    op.drop_column('lemma', 'article')
    op.drop_column('lemma', 'plural_form')
    op.drop_column('lemma', 'verb_type')
    op.drop_column('lemma', 'auxiliary_verb')
    op.drop_column('lemma', 'register')


def downgrade() -> None:
    op.add_column('lemma', sa.Column('gender', sa.String(), nullable=True))
    op.add_column('lemma', sa.Column('article', sa.String(), nullable=True))
    op.add_column('lemma', sa.Column('plural_form', sa.String(), nullable=True))
    op.add_column('lemma', sa.Column('verb_type', sa.String(), nullable=True))
    op.add_column('lemma', sa.Column('auxiliary_verb', sa.String(), nullable=True))
    op.add_column('lemma', sa.Column('register', sa.String(), nullable=True))
