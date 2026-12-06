"""Add revoked_at_utc to subscription for backend overrule

Revision ID: 090_subscription_revoked_at
Revises: 089_subscription_table
Create Date: 2025-03-02

"""
import sqlalchemy as sa
from sqlalchemy import inspect

from alembic import op

revision = '090_subscription_revoked_at'
down_revision = '089_subscription_table'
branch_labels = None
depends_on = None


def _column_exists(conn, table: str, column: str) -> bool:
    insp = inspect(conn)
    cols = [c["name"] for c in insp.get_columns(table)]
    return column in cols


def upgrade() -> None:
    conn = op.get_bind()
    if not _column_exists(conn, "subscription", "revoked_at_utc"):
        op.add_column(
            'subscription',
            sa.Column('revoked_at_utc', sa.DateTime(timezone=True), nullable=True),
        )


def downgrade() -> None:
    op.drop_column('subscription', 'revoked_at_utc')
