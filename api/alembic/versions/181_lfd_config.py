"""Admin settings move to the shared lfd-config: app_setting's rows into lfd_config.

Each override keeps its value and time; who changed it becomes their email. The history
starts with one row per override. app_setting is dropped.

Revision ID: 181_lfd_config
Revises: 180_lfd_jobs_v03
"""

from datetime import timezone

import sqlalchemy as sa
from lfd_config import config_tables

from alembic import op

revision = "181_lfd_config"
down_revision = "180_lfd_jobs_v03"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    current, history = config_tables(sa.MetaData())
    current.create(bind, checkfirst=True)
    history.create(bind, checkfirst=True)
    if not sa.inspect(bind).has_table("app_setting"):
        return
    rows = bind.execute(sa.text(
        'SELECT s.key, s.value_json, s.updated_at, u.email '
        'FROM app_setting s LEFT JOIN "user" u ON u.id = s.updated_by_user_id'
    )).all()
    for key, value, at, email in rows:
        at = at.replace(tzinfo=timezone.utc) if at.tzinfo is None else at
        bind.execute(current.insert().values(key=key, value=value, updated_at=at, updated_by=email))
        bind.execute(history.insert().values(key=key, value=value, changed_at=at, changed_by=email))
    op.drop_table("app_setting")


def downgrade() -> None:
    op.create_table(
        "app_setting",
        sa.Column("key", sa.String(64), primary_key=True),
        sa.Column("value_json", sa.Text(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.Column("updated_by_user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=True),
    )
    op.execute(
        "INSERT INTO app_setting (key, value_json, updated_at) "
        "SELECT key, value, updated_at AT TIME ZONE 'UTC' FROM lfd_config"
    )
    op.drop_table("lfd_config_history")
    op.drop_table("lfd_config")
