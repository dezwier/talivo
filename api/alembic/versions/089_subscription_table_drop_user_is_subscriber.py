"""Subscription table and drop user.is_subscriber

Revision ID: 089_subscription_table
Revises: 088_push_trophy_enabled
Create Date: 2025-03-02

"""
from datetime import datetime, timezone

import sqlalchemy as sa
from sqlalchemy import text

from alembic import op

revision = '089_subscription_table'
down_revision = '088_push_trophy_enabled'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # 1. Create subscription table
    op.create_table(
        'subscription',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.Integer(), nullable=False),
        sa.Column('store', sa.String(length=32), nullable=False),
        sa.Column('store_subscription_id', sa.String(length=512), nullable=False),
        sa.Column('product_id', sa.String(length=64), nullable=False),
        sa.Column('status', sa.String(length=32), nullable=False),
        sa.Column('expires_at_utc', sa.DateTime(timezone=True), nullable=False),
        sa.Column('started_at_utc', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['user.id']),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('user_id', 'store', name='uq_subscription_user_store'),
    )
    op.create_index(op.f('ix_subscription_user_id'), 'subscription', ['user_id'], unique=False)
    op.create_index(op.f('ix_subscription_store'), 'subscription', ['store'], unique=False)
    op.create_index('ix_subscription_store_subscription_id', 'subscription', ['store', 'store_subscription_id'], unique=False)

    # 2. Backfill legacy subscribers: one row per user with is_subscriber = true
    conn = op.get_bind()
    now = datetime.now(timezone.utc)
    eternal = datetime(2099, 12, 31, 23, 59, 59, tzinfo=timezone.utc)  # eternal for legacy
    conn.execute(
        text("""
            INSERT INTO subscription (user_id, store, store_subscription_id, product_id, status, expires_at_utc, started_at_utc, created_at, updated_at)
            SELECT id, 'legacy', 'legacy-' || id, 'premium', 'active', :eternal, :now, :now, :now
            FROM "user"
            WHERE is_subscriber = true
        """),
        {"eternal": eternal, "now": now},
    )

    # 3. Drop user.is_subscriber
    op.drop_column('user', 'is_subscriber')


def downgrade() -> None:
    # 1. Re-add user.is_subscriber
    op.add_column(
        'user',
        sa.Column('is_subscriber', sa.Boolean(), nullable=False, server_default=sa.false()),
    )
    # Restore legacy subscribers from subscription table (legacy store)
    conn = op.get_bind()
    conn.execute(
        text("""
            UPDATE "user" u
            SET is_subscriber = true
            WHERE EXISTS (
                SELECT 1 FROM subscription s
                WHERE s.user_id = u.id AND s.store = 'legacy' AND s.status = 'active'
            )
        """)
    )
    op.alter_column('user', 'is_subscriber', server_default=None)

    # 2. Drop subscription table
    op.drop_index('ix_subscription_store_subscription_id', table_name='subscription')
    op.drop_index(op.f('ix_subscription_store'), table_name='subscription')
    op.drop_index(op.f('ix_subscription_user_id'), table_name='subscription')
    op.drop_table('subscription')
