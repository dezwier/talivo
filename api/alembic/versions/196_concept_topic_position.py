"""A card's place in its vocab pack: concept_topic.position and group_name.

Packs list their cards in a fixed order, group by group; lessons, the dictionary and exports
follow it. Null in decks without an order.

Revision ID: 196_concept_topic_position
Revises: 195_lesson_client_id
"""

import sqlalchemy as sa

from alembic import op

revision = "196_concept_topic_position"
down_revision = "195_lesson_client_id"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("concept_topic", sa.Column("position", sa.Integer(), nullable=True))
    op.add_column("concept_topic", sa.Column("group_name", sa.String(), nullable=True))
    op.create_index("ix_concept_topic_topic_position", "concept_topic", ["topic_id", "position"])


def downgrade() -> None:
    op.drop_index("ix_concept_topic_topic_position", table_name="concept_topic")
    op.drop_column("concept_topic", "group_name")
    op.drop_column("concept_topic", "position")
