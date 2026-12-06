"""Drop user.country (trophies now per learning language, not per country)

Revision ID: 086_drop_user_country
Revises: 085_trophy_language_code
Create Date: 2025-02-27

"""
import sqlalchemy as sa

from alembic import op

revision = '086_drop_user_country'
down_revision = '085_trophy_language_code'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_index(op.f('ix_user_country'), table_name='user')
    op.drop_column('user', 'country')


def downgrade() -> None:
    op.add_column('user', sa.Column('country', sa.String(length=2), nullable=True))
    op.create_index(op.f('ix_user_country'), 'user', ['country'], unique=False)
