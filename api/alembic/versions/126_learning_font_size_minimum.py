"""Floor script.learning_font_size tuned values to at least 1.2.

Revision ID: 126_learning_font_size_minimum
Revises: 125_script_learning_font_size
Create Date: 2026-05-03
"""

from alembic import op
import sqlalchemy as sa


revision = "126_learning_font_size_minimum"
down_revision = "125_script_learning_font_size"
branch_labels = None
depends_on = None


def upgrade() -> None:
    connection = op.get_bind()
    connection.execute(
        sa.text(
            "UPDATE script SET learning_font_size = GREATEST(learning_font_size, 1.2) "
            "WHERE learning_font_size > 1.0"
        ),
    )


def downgrade() -> None:
    # Non-lossy downgrade: cannot restore previous fractional values.
    pass
