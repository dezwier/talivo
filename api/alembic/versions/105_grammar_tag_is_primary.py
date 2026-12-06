"""Add is_primary to grammar_tag, unique one primary per lemma, wipe existing tags.

Revision ID: 105_grammar_tag_is_primary
Revises: 104_user_grammar_tbl
Create Date: 2026-04-05

Deletes all rows in grammar_tag (cannot be restored on downgrade).
"""
import sqlalchemy as sa

from alembic import op

revision = "105_grammar_tag_is_primary"
down_revision = "104_user_grammar_tbl"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "grammar_tag",
        sa.Column(
            "is_primary",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
    )
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.create_index(
            "uq_grammar_tag_one_primary_per_lemma",
            "grammar_tag",
            ["lemma_id"],
            unique=True,
            postgresql_where=sa.text("is_primary"),
        )
    op.execute(sa.text("DELETE FROM grammar_tag"))


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.drop_index("uq_grammar_tag_one_primary_per_lemma", table_name="grammar_tag")
    op.drop_column("grammar_tag", "is_primary")
