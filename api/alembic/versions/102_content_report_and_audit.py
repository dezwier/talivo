"""Content report table and updated_by_user_id on concept and lemma.

Revision ID: 102_content_report_audit
Revises: 101_merge_article_step
Create Date: 2026-04-02

"""
import sqlalchemy as sa

from alembic import op

revision = "102_content_report_audit"
down_revision = "101_merge_article_step"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "concept",
        sa.Column("updated_by_user_id", sa.Integer(), nullable=True),
    )
    op.create_foreign_key(
        "fk_concept_updated_by_user_id",
        "concept",
        "user",
        ["updated_by_user_id"],
        ["id"],
    )

    op.add_column(
        "lemma",
        sa.Column("updated_by_user_id", sa.Integer(), nullable=True),
    )
    op.create_foreign_key(
        "fk_lemma_updated_by_user_id",
        "lemma",
        "user",
        ["updated_by_user_id"],
        ["id"],
    )

    op.create_table(
        "content_report",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("concept_id", sa.Integer(), nullable=False),
        sa.Column("lemma_source_id", sa.Integer(), nullable=True),
        sa.Column("lemma_target_id", sa.Integer(), nullable=True),
        sa.Column("reported_by_user_id", sa.Integer(), nullable=False),
        sa.Column("owned_by_user_id", sa.Integer(), nullable=False),
        sa.Column("reason_text", sa.String(), nullable=True),
        sa.Column("reason_code", sa.String(length=64), nullable=False),
        sa.Column("status", sa.String(length=32), nullable=False, server_default="new"),
        sa.Column("priority", sa.Integer(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("image_url", sa.String(), nullable=True),
        sa.ForeignKeyConstraint(["concept_id"], ["concept.id"]),
        sa.ForeignKeyConstraint(["lemma_source_id"], ["lemma.id"]),
        sa.ForeignKeyConstraint(["lemma_target_id"], ["lemma.id"]),
        sa.ForeignKeyConstraint(["reported_by_user_id"], ["user.id"]),
        sa.ForeignKeyConstraint(["owned_by_user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_content_report_concept_id"),
        "content_report",
        ["concept_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_content_report_status"),
        "content_report",
        ["status"],
        unique=False,
    )
    op.create_index(
        op.f("ix_content_report_created_at"),
        "content_report",
        ["created_at"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(op.f("ix_content_report_created_at"), table_name="content_report")
    op.drop_index(op.f("ix_content_report_status"), table_name="content_report")
    op.drop_index(op.f("ix_content_report_concept_id"), table_name="content_report")
    op.drop_table("content_report")

    op.drop_constraint("fk_lemma_updated_by_user_id", "lemma", type_="foreignkey")
    op.drop_column("lemma", "updated_by_user_id")

    op.drop_constraint("fk_concept_updated_by_user_id", "concept", type_="foreignkey")
    op.drop_column("concept", "updated_by_user_id")
