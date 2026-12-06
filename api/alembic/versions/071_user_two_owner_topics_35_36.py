"""User 2 as owner of topics 35 and 36

Revision ID: 071_user2_owner_35_36
Revises: 070_public_owner_7
Create Date: 2025-02-23

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '071_user2_owner_35_36'
down_revision = '070_public_owner_7'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Set owner=false for topics 35 and 36 for any user other than 2
    op.execute(sa.text("""
        UPDATE user_topic
        SET owner = false
        WHERE topic_id IN (35, 36) AND user_id != 2
    """))
    # Ensure user 2 has owner row for topics 35 and 36 (insert if missing)
    op.execute(sa.text("""
        INSERT INTO user_topic (user_id, topic_id, owner, liked, subscribed, shared)
        SELECT 2, v.id, true, false, false, false
        FROM (VALUES (35), (36)) AS v(id)
        WHERE NOT EXISTS (
            SELECT 1 FROM user_topic ut
            WHERE ut.user_id = 2 AND ut.topic_id = v.id
        )
    """))
    # Set owner=true for user 2 on topics 35 and 36
    op.execute(sa.text("""
        UPDATE user_topic
        SET owner = true
        WHERE user_id = 2 AND topic_id IN (35, 36)
    """))


def downgrade() -> None:
    pass
