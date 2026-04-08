"""Add user_user relationships and user report target fields.

Revision ID: 110_user_user_rel_report
Revises: 109_topic_share_req_pref
Create Date: 2026-04-08
"""

from alembic import op
import sqlalchemy as sa


revision = "110_user_user_rel_report"
down_revision = "109_topic_share_req_pref"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "user_user",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("user_id1", sa.Integer(), sa.ForeignKey("user.id"), nullable=False),
        sa.Column("user_id2", sa.Integer(), sa.ForeignKey("user.id"), nullable=False),
        sa.Column("relationship_type", sa.String(length=32), nullable=False),
        sa.Column("action_user_id", sa.Integer(), sa.ForeignKey("user.id"), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.CheckConstraint("user_id1 < user_id2", name="ck_user_user_user_id_order"),
        sa.UniqueConstraint("user_id1", "user_id2", name="uq_user_user_pair"),
    )
    op.create_index("ix_user_user_user_id1", "user_user", ["user_id1"])
    op.create_index("ix_user_user_user_id2", "user_user", ["user_id2"])
    op.create_index("ix_user_user_relationship_type", "user_user", ["relationship_type"])

    op.add_column(
        "content_report",
        sa.Column("report_target_type", sa.String(length=16), nullable=False, server_default="card"),
    )
    op.add_column(
        "content_report",
        sa.Column("reported_user_id", sa.Integer(), nullable=True),
    )
    op.create_foreign_key(
        "fk_content_report_reported_user_id_user",
        "content_report",
        "user",
        ["reported_user_id"],
        ["id"],
    )
    op.create_index("ix_content_report_report_target_type", "content_report", ["report_target_type"])
    op.alter_column("content_report", "concept_id", existing_type=sa.Integer(), nullable=True)


def downgrade() -> None:
    op.alter_column("content_report", "concept_id", existing_type=sa.Integer(), nullable=False)
    op.drop_index("ix_content_report_report_target_type", table_name="content_report")
    op.drop_constraint("fk_content_report_reported_user_id_user", "content_report", type_="foreignkey")
    op.drop_column("content_report", "reported_user_id")
    op.drop_column("content_report", "report_target_type")

    op.drop_index("ix_user_user_relationship_type", table_name="user_user")
    op.drop_index("ix_user_user_user_id2", table_name="user_user")
    op.drop_index("ix_user_user_user_id1", table_name="user_user")
    op.drop_table("user_user")
