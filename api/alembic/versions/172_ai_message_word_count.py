"""Add ai_message.word_count / correct_word_count for the communication track.

Revision ID: 172_ai_message_words
Revises: 171_ug_is_read
Create Date: 2026-09-03

Backfills word_count for existing user turns with the same whitespace +
apostrophe split the app uses everywhere else for word tokens.
"""
import sqlalchemy as sa

from alembic import op

# pylint: disable=no-member

revision = "172_ai_message_words"
down_revision = "171_ug_is_read"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "ai_message",
        sa.Column(
            "word_count",
            sa.Integer(),
            nullable=False,
            server_default="0",
        ),
    )
    op.add_column(
        "ai_message",
        sa.Column("correct_word_count", sa.Integer(), nullable=True),
    )

    # Postgres is the only deployed dialect; SQLite dev databases keep 0 and
    # start counting from the next sent message.
    if op.get_bind().dialect.name == "postgresql":
        op.execute(
            """
            UPDATE ai_message
            SET word_count = (
                SELECT count(*)
                FROM unnest(
                    regexp_split_to_array(coalesce(text, ''), E'[\\s'']+')
                ) AS token
                WHERE btrim(token) <> ''
            )
            WHERE role = 'user'
            """
        )


def downgrade() -> None:
    op.drop_column("ai_message", "correct_word_count")
    op.drop_column("ai_message", "word_count")
