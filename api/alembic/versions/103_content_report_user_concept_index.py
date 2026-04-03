"""Index for latest content report lookup by reporter and concept.

Revision ID: 103_cr_user_concept_idx (must be <= 32 chars for alembic_version.version_num)
Revises: 102_content_report_audit
Create Date: 2026-04-03

"""
from alembic import op

revision = "103_cr_user_concept_idx"
down_revision = "102_content_report_audit"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_index(
        "ix_content_report_reported_by_concept_created",
        "content_report",
        ["reported_by_user_id", "concept_id", "created_at"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(
        "ix_content_report_reported_by_concept_created",
        table_name="content_report",
    )
