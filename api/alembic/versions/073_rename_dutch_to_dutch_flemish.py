"""Rename Dutch to Dutch (Flemish) in languages table

Revision ID: 073_dutch_flemish
Revises: 072_lotr_user_one
Create Date: 2025-02-23

"""
from alembic import op

# revision identifiers, used by Alembic.
revision = '073_dutch_flemish'
down_revision = '072_lotr_user_one'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        "UPDATE languages SET name = 'Dutch (Flemish)' WHERE code = 'nl'"
    )


def downgrade() -> None:
    op.execute(
        "UPDATE languages SET name = 'Dutch' WHERE code = 'nl'"
    )
