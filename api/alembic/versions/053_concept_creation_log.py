"""Concept creation log for daily quota (count created today regardless of deletions)

Revision ID: 053_concept_creation_log
Revises: 052_timezone
Create Date: 2025-02-12

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '053_concept_creation_log'
down_revision = '052_timezone'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        'concept_creation_log',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.Integer(), nullable=False),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['user.id'], ),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index(op.f('ix_concept_creation_log_user_id'), 'concept_creation_log', ['user_id'], unique=False)

    # Backfill: one log row per existing concept so "created today" count stays correct
    op.execute(sa.text(
        "INSERT INTO concept_creation_log (user_id, created_at) SELECT user_id, created_at FROM concept"
    ))


def downgrade() -> None:
    op.drop_index(op.f('ix_concept_creation_log_user_id'), table_name='concept_creation_log')
    op.drop_table('concept_creation_log')
