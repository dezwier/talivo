"""Add friend-request push notification preference on user

Revision ID: 111_push_friend_req_pref
Revises: 110_user_user_rel_report
Create Date: 2026-04-09
"""

import sqlalchemy as sa

from alembic import op

revision = "111_push_friend_req_pref"
down_revision = "110_user_user_rel_report"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "user",
        sa.Column(
            "push_friend_requests_enabled",
            sa.Boolean(),
            nullable=False,
            server_default=sa.true(),
        ),
    )


def downgrade() -> None:
    op.drop_column("user", "push_friend_requests_enabled")
