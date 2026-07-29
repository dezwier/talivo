"""Unique bind store purchase ids to one account.

Revision ID: 153_sub_store_id_unique
Revises: 152_drop_gb_usage_log
Create Date: 2026-07-29
"""

from alembic import op

revision = "153_sub_store_id_unique"
down_revision = "152_drop_gb_usage_log"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # If a purchase token was already linked to multiple accounts, keep the
    # oldest row so the unique constraint can be applied.
    op.execute(
        """
        DELETE FROM subscription a
        USING subscription b
        WHERE a.store = b.store
          AND a.store_subscription_id = b.store_subscription_id
          AND a.id > b.id
        """
    )
    op.drop_index(
        "ix_subscription_store_subscription_id",
        table_name="subscription",
    )
    op.create_index(
        "uq_subscription_store_subscription_id",
        "subscription",
        ["store", "store_subscription_id"],
        unique=True,
    )


def downgrade() -> None:
    op.drop_index(
        "uq_subscription_store_subscription_id",
        table_name="subscription",
    )
    op.create_index(
        "ix_subscription_store_subscription_id",
        "subscription",
        ["store", "store_subscription_id"],
        unique=False,
    )
