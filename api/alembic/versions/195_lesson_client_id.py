"""A lesson's id from the app: lesson.client_id, unique per user.

The app saves a finished lesson on the phone and sends it until the API answers. Without an id
of its own, a lesson whose answer got lost was recorded again on the retry.

Revision ID: 195_lesson_client_id
Revises: 194_lemma_word_variant
"""

import sqlalchemy as sa

from alembic import op

revision = "195_lesson_client_id"
down_revision = "194_lemma_word_variant"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("lesson", sa.Column("client_id", sa.String(length=64), nullable=True))
    op.create_unique_constraint("uq_lesson_user_client_id", "lesson", ["user_id", "client_id"])


def downgrade() -> None:
    op.drop_constraint("uq_lesson_user_client_id", "lesson", type_="unique")
    op.drop_column("lesson", "client_id")
