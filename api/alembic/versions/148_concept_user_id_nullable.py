"""Allow concept.user_id to be null when creator account is deleted.

Revision ID: 148_concept_user_null
Revises: 147_starter_topics_bf
Create Date: 2026-05-20
"""

import sqlalchemy as sa

from alembic import op

revision = "148_concept_user_null"
down_revision = "147_starter_topics_bf"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.alter_column(
        "concept",
        "user_id",
        existing_type=sa.Integer(),
        nullable=True,
    )


def downgrade() -> None:
    op.execute(sa.text("DELETE FROM concept WHERE user_id IS NULL"))
    op.alter_column(
        "concept",
        "user_id",
        existing_type=sa.Integer(),
        nullable=False,
    )
