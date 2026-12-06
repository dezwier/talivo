"""Fix owner=true for user_id=1 where subscribed=true and shared=false

Revision ID: 069_fix_user_one_owner
Revises: 068_ro
Create Date: 2025-02-23

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '069_fix_user_one_owner'
down_revision = '068_ro'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Set owner=true for user_topic rows where user_id=1, subscribed=true, shared=false
    op.execute(sa.text("""
        UPDATE user_topic
        SET owner = true
        WHERE user_id = 1
          AND subscribed = true
          AND shared = false
    """))


def downgrade() -> None:
    # Revert: set owner=false for those same rows (best-effort rollback)
    op.execute(sa.text("""
        UPDATE user_topic
        SET owner = false
        WHERE user_id = 1
          AND subscribed = true
          AND shared = false
    """))
