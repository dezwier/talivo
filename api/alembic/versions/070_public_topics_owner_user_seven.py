"""Public topics: only user_id 7 as owner

Revision ID: 070_public_owner_7
Revises: 069_fix_user_one_owner
Create Date: 2025-02-23

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '070_public_owner_7'
down_revision = '069_fix_user_one_owner'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # 1. For all public topics, set owner=false for any user other than 7
    op.execute(sa.text("""
        UPDATE user_topic ut
        SET owner = false
        FROM topic t
        WHERE ut.topic_id = t.id
          AND t.visibility = 'public'
          AND ut.user_id != 7
    """))
    # 2. Ensure user 7 has an owner row for every public topic (insert if missing)
    op.execute(sa.text("""
        INSERT INTO user_topic (user_id, topic_id, owner, liked, subscribed, shared)
        SELECT 7, t.id, true, false, false, false
        FROM topic t
        WHERE t.visibility = 'public'
          AND NOT EXISTS (
            SELECT 1 FROM user_topic ut
            WHERE ut.user_id = 7 AND ut.topic_id = t.id
          )
    """))
    # 3. Set owner=true for user 7 on public topics where they already had a row
    op.execute(sa.text("""
        UPDATE user_topic ut
        SET owner = true
        FROM topic t
        WHERE ut.topic_id = t.id
          AND t.visibility = 'public'
          AND ut.user_id = 7
    """))


def downgrade() -> None:
    # Cannot reliably restore previous owners; no-op.
    pass
