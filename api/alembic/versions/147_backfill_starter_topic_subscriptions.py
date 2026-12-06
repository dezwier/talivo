"""Backfill starter Oxford A1 topic subscriptions for existing users.

Revision ID: 147_starter_topics_bf
Revises: 146_arabic_variants
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "147_starter_topics_bf"
down_revision = "146_arabic_variants"
branch_labels = None
depends_on = None

_STARTER_TOPIC_NAMES = (
    "oxford a1 - nouns",
    "oxford a1 - verbs",
    "oxford a1 - adjectives",
)
_NAMES_SQL = ", ".join(repr(name) for name in _STARTER_TOPIC_NAMES)


def upgrade() -> None:
    op.execute(
        sa.text(
            f"""
            INSERT INTO user_topic (
                user_id,
                topic_id,
                owner,
                liked,
                subscribed,
                shared,
                share_status
            )
            SELECT
                u.id,
                t.id,
                false,
                false,
                true,
                false,
                'none'
            FROM "user" u
            CROSS JOIN topic t
            WHERE lower(trim(t.name)) IN ({_NAMES_SQL})
              AND t.visibility = 'public'
              AND NOT EXISTS (
                  SELECT 1
                  FROM user_topic ut
                  WHERE ut.user_id = u.id
                    AND ut.topic_id = t.id
              )
            """
        )
    )
    op.execute(
        sa.text(
            f"""
            UPDATE user_topic
            SET subscribed = true
            WHERE (user_id, topic_id) IN (
                SELECT ut.user_id, ut.topic_id
                FROM user_topic ut
                JOIN topic t ON t.id = ut.topic_id
                WHERE lower(trim(t.name)) IN ({_NAMES_SQL})
                  AND t.visibility = 'public'
                  AND ut.owner = false
                  AND ut.subscribed = false
            )
            """
        )
    )


def downgrade() -> None:
    # Irreversible data backfill.
    pass
