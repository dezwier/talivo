"""Drop user.password: every user signs in through Firebase.

All users have a firebase_uid (checked 2026-12-04: 48 of 48), so the
pre-Firebase SHA-256 hashes are unused.

Revision ID: 176_drop_user_password
Revises: 175_drop_legacy_auth
Create Date: 2026-12-04
"""

import sqlalchemy as sa

from alembic import op

revision = "176_drop_user_password"
down_revision = "175_drop_legacy_auth"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_column("user", "password")


def downgrade() -> None:
    op.add_column("user", sa.Column("password", sa.String(), nullable=True))
