"""Ensure every script.learning_font_size is at least 1.2.

Revision ID: 127_script_learning_font_size_minimum_all
Revises: 126_learning_font_size_minimum
Create Date: 2026-05-03
"""

from alembic import op
import sqlalchemy as sa


revision = "127_script_learning_font_size_minimum_all"
down_revision = "126_learning_font_size_minimum"
branch_labels = None
depends_on = None


def upgrade() -> None:
    connection = op.get_bind()
    connection.execute(
        sa.text(
            "UPDATE script SET learning_font_size = GREATEST(learning_font_size, 1.2)"
        ),
    )
    op.alter_column(
        "script",
        "learning_font_size",
        server_default="1.2",
        existing_type=sa.Float(),
        existing_nullable=False,
    )


def downgrade() -> None:
    op.alter_column(
        "script",
        "learning_font_size",
        server_default="1.0",
        existing_type=sa.Float(),
        existing_nullable=False,
    )
    # Row values are not restored.
