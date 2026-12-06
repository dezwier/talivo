"""Trophy: add language_code (per learning language + all), drop country, new unique constraint

Revision ID: 085_trophy_language_code
Revises: 084_trophy_table
Create Date: 2025-02-27

"""
import sqlalchemy as sa

from alembic import op

revision = '085_trophy_language_code'
down_revision = '084_trophy_table'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column('trophy', sa.Column('language_code', sa.String(length=8), nullable=True))
    op.create_index(op.f('ix_trophy_language_code'), 'trophy', ['language_code'], unique=False)
    op.drop_constraint('uq_trophy_user_category_period', 'trophy', type_='unique')
    op.drop_column('trophy', 'country')
    op.create_unique_constraint(
        'uq_trophy_user_category_period_lang',
        'trophy',
        ['user_id', 'category', 'period_type', 'period_start', 'language_code'],
    )


def downgrade() -> None:
    op.drop_constraint('uq_trophy_user_category_period_lang', 'trophy', type_='unique')
    op.add_column('trophy', sa.Column('country', sa.String(length=2), nullable=True))
    op.drop_index(op.f('ix_trophy_language_code'), table_name='trophy')
    op.drop_column('trophy', 'language_code')
    op.create_unique_constraint(
        'uq_trophy_user_category_period',
        'trophy',
        ['user_id', 'category', 'period_type', 'period_start'],
    )
