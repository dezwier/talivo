"""content_report on the shared lfd-moderation: one target_type + target_id per report.

card reports: target_id = concept_id; user reports: target_id = reported_user_id.
No foreign key on target_id, and lemma sides are set to NULL when a lemma goes,
so deleting reported content no longer fails on its reports.

Revision ID: 178_content_report_targets
Revises: 177_lfd_llm_usage
Create Date: 2026-12-05
"""

import sqlalchemy as sa

from alembic import op

revision = "178_content_report_targets"
down_revision = "177_lfd_llm_usage"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.alter_column("content_report", "report_target_type", new_column_name="target_type")
    op.add_column("content_report", sa.Column("target_id", sa.Integer(), nullable=True))
    op.execute(
        "UPDATE content_report SET target_id = "
        "CASE WHEN target_type = 'user' THEN reported_user_id ELSE concept_id END"
    )
    op.execute("DELETE FROM content_report WHERE target_id IS NULL")
    op.alter_column("content_report", "target_id", nullable=False)

    op.execute("DROP INDEX IF EXISTS ix_content_report_reported_by_concept_created")
    op.execute("DROP INDEX IF EXISTS ix_content_report_concept_id")
    op.execute("DROP INDEX IF EXISTS ix_content_report_report_target_type")
    op.execute("ALTER TABLE content_report DROP CONSTRAINT IF EXISTS content_report_concept_id_fkey")
    op.execute("ALTER TABLE content_report DROP CONSTRAINT IF EXISTS fk_content_report_reported_user_id_user")
    op.drop_column("content_report", "concept_id")
    op.drop_column("content_report", "reported_user_id")

    for side in ("lemma_source_id", "lemma_target_id"):
        op.execute(f"ALTER TABLE content_report DROP CONSTRAINT IF EXISTS content_report_{side}_fkey")
        op.create_foreign_key(
            f"content_report_{side}_fkey", "content_report", "lemma", [side], ["id"], ondelete="SET NULL"
        )
    op.alter_column("content_report", "owned_by_user_id", existing_type=sa.Integer(), nullable=True)
    op.create_index(
        "ix_content_report_reporter_target",
        "content_report",
        ["reported_by_user_id", "target_type", "target_id", "created_at"],
    )


def downgrade() -> None:
    op.drop_index("ix_content_report_reporter_target", table_name="content_report")
    op.add_column("content_report", sa.Column("concept_id", sa.Integer(), nullable=True))
    op.add_column("content_report", sa.Column("reported_user_id", sa.Integer(), nullable=True))
    op.execute("UPDATE content_report SET concept_id = target_id WHERE target_type = 'card'")
    op.execute("UPDATE content_report SET reported_user_id = target_id WHERE target_type = 'user'")
    op.drop_column("content_report", "target_id")
    op.alter_column("content_report", "target_type", new_column_name="report_target_type")
    op.create_index("ix_content_report_report_target_type", "content_report", ["report_target_type"])
    op.create_index(
        "ix_content_report_reported_by_concept_created",
        "content_report",
        ["reported_by_user_id", "concept_id", "created_at"],
    )
