"""In-app notifications for flashcard exports: user_notification.flashcard_export_id.

A finished (or failed) export adds a row to the inbox; tapping it opens the export.
No foreign key: deleting an export deletes its rows, and a swept export's rows stay.

Revision ID: 193_notification_export
Revises: 192_flashcard_export
"""

import sqlalchemy as sa

from alembic import op

revision = "193_notification_export"
down_revision = "192_flashcard_export"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("user_notification", sa.Column("flashcard_export_id", sa.String(length=36), nullable=True))
    op.create_index(
        "ix_user_notification_flashcard_export_id", "user_notification", ["flashcard_export_id"]
    )


def downgrade() -> None:
    op.drop_index("ix_user_notification_flashcard_export_id", table_name="user_notification")
    op.drop_column("user_notification", "flashcard_export_id")
