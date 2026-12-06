"""Remove leitner_max_bins, leitner_algorithm, leitner_interval_factor from user

Revision ID: 046_remove_leitner
Revises: 045_concept_cleanup
Create Date: 2025-02-03 00:00:00.000000

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '046_remove_leitner'
down_revision = '045_concept_cleanup'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_column('user', 'leitner_interval_factor')
    op.drop_column('user', 'leitner_algorithm')
    op.drop_column('user', 'leitner_max_bins')


def downgrade() -> None:
    op.add_column('user', sa.Column('leitner_max_bins', sa.Integer(), nullable=False, server_default='7'))
    op.add_column('user', sa.Column('leitner_algorithm', sa.String(), nullable=False, server_default='fibonacci'))
    op.add_column('user', sa.Column('leitner_interval_factor', sa.Float(), nullable=True))
