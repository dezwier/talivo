"""Profiles: a shared avatar id instead of an uploaded photo.

Adds user.avatar (one of lfd_account's AVATAR_IDS; null shows the user's fallback avatar) and
drops user.image_url. See learnfromdata/shared/account/SPEC.md, "Avatars".

Revision ID: 184_user_avatar
Revises: 183_lfd_job_runs
"""

import sqlalchemy as sa

from alembic import op

revision = "184_user_avatar"
down_revision = "183_lfd_job_runs"
branch_labels = None
depends_on = None


def upgrade() -> None:
    with op.batch_alter_table("user") as batch:
        batch.add_column(sa.Column("avatar", sa.String(length=8), nullable=True))
        batch.drop_column("image_url")


def downgrade() -> None:
    with op.batch_alter_table("user") as batch:
        batch.add_column(sa.Column("image_url", sa.String(), nullable=True))
        batch.drop_column("avatar")
