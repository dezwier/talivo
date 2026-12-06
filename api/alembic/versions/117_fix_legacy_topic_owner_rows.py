"""Fix legacy duplicate direct topic owners.

Revision ID: 117_fix_legacy_topic_owner_rows
Revises: 116_jp_script_order
Create Date: 2026-04-15
"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = "117_fix_legacy_topic_owner_rows"
down_revision = "116_jp_script_order"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Keep exactly one direct owner per topic (the lowest user_id among rows
    # where ownership was not granted through a share request).
    # Do NOT touch accepted/pending share rows (share_requested_by_user_id is not null).
    op.execute(
        sa.text(
            """
            WITH first_direct_owner AS (
                SELECT
                    topic_id,
                    MIN(user_id) AS first_owner_id
                FROM user_topic
                WHERE owner = true
                  AND share_requested_by_user_id IS NULL
                GROUP BY topic_id
            )
            UPDATE user_topic ut
            SET owner = false
            FROM first_direct_owner fdo
            WHERE ut.topic_id = fdo.topic_id
              AND ut.owner = true
              AND ut.share_requested_by_user_id IS NULL
              AND ut.user_id <> fdo.first_owner_id
            """
        )
    )


def downgrade() -> None:
    # Irreversible data cleanup.
    pass

