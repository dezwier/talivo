"""Add user_lemma.graduated_at for period-based graduated leaderboard

Revision ID: 083_user_lemma_graduated_at
Revises: 082_user_country_trophy
Create Date: 2025-02-27

"""
import sqlalchemy as sa

from alembic import op

revision = '083_user_lemma_graduated_at'
down_revision = '082_user_country_trophy'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column('user_lemma', sa.Column('graduated_at', sa.DateTime(), nullable=True))
    # Backfill: set graduated_at = last_review_time for existing rows with leitner_bin >= 10
    op.execute("""
        UPDATE user_lemma
        SET graduated_at = COALESCE(last_review_time, created_time)
        WHERE leitner_bin >= 10 AND graduated_at IS NULL
    """)


def downgrade() -> None:
    op.drop_column('user_lemma', 'graduated_at')
