"""Analytics: the shared lfd-analytics table lfd_events.

Revision ID: 182_lfd_events
Revises: 181_lfd_config
"""

import sqlalchemy as sa
from lfd_analytics import analytics_tables

from alembic import op

revision = "182_lfd_events"
down_revision = "181_lfd_config"
branch_labels = None
depends_on = None


def upgrade() -> None:
    analytics_tables(sa.MetaData()).create(op.get_bind(), checkfirst=True)


def downgrade() -> None:
    op.drop_table("lfd_events")
