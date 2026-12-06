"""lfd_llm_usage: one row per OpenAI call (shared lfd-llm, learnfromdata shared/llm).

Revision ID: 177_lfd_llm_usage
Revises: 176_drop_user_password
Create Date: 2026-12-04
"""

from lfd_llm import usage_table
from sqlalchemy import MetaData

from alembic import op

revision = "177_lfd_llm_usage"
down_revision = "176_drop_user_password"
branch_labels = None
depends_on = None


def upgrade() -> None:
    usage_table(MetaData()).create(op.get_bind(), checkfirst=True)


def downgrade() -> None:
    usage_table(MetaData()).drop(op.get_bind(), checkfirst=True)
