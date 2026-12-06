"""Drop pre-Firebase account linking: user_auth_identity and user.unlinked_firebase_providers.

Firebase holds every credential and linked provider (learnfromdata
shared/account/SPEC.md). user.password stays until
scripts/import_firebase_users.py has moved the last password users to Firebase.

Revision ID: 175_drop_legacy_auth
Revises: 174_merge_cefr_topics
Create Date: 2026-12-04
"""

import sqlalchemy as sa

from alembic import op

revision = "175_drop_legacy_auth"
down_revision = "174_merge_cefr_topics"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_table("user_auth_identity")
    op.drop_column("user", "unlinked_firebase_providers")


def downgrade() -> None:
    op.add_column("user", sa.Column("unlinked_firebase_providers", sa.String(), nullable=True))
    op.create_table(
        "user_auth_identity",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("provider", sa.String(), nullable=False),
        sa.Column("provider_user_id", sa.String(), nullable=False),
        sa.Column("email", sa.String(), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "provider", "provider_user_id", name="uq_user_auth_identity_provider_provider_user_id"
        ),
    )
    op.create_index("ix_user_auth_identity_provider", "user_auth_identity", ["provider"])
    op.create_index("ix_user_auth_identity_provider_user_id", "user_auth_identity", ["provider_user_id"])
    op.create_index("ix_user_auth_identity_user_id", "user_auth_identity", ["user_id"])
