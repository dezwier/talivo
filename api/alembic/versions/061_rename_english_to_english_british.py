"""Rename English to English (British) in languages table

Revision ID: 061_english_british
Revises: 060_is_admin
Create Date: 2025-02-22

"""
from alembic import op

# revision identifiers, used by Alembic.
revision = '061_english_british'
down_revision = '060_is_admin'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        "UPDATE languages SET name = 'English (British)' WHERE code = 'en'"
    )


def downgrade() -> None:
    op.execute(
        "UPDATE languages SET name = 'English' WHERE code = 'en'"
    )
