"""Index user_notification on (user_id, read) for the per-user unread lookups.

Revision ID: 191_user_notification_index
Revises: 190_grammar_article_versions
"""

from alembic import op

revision = "191_user_notification_index"
down_revision = "190_grammar_article_versions"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_index("ix_user_notification_user_id_read", "user_notification", ["user_id", "read"])


def downgrade() -> None:
    op.drop_index("ix_user_notification_user_id_read", table_name="user_notification")
