"""Set user_id=1 for all concepts in Lord of the Rings topic

Revision ID: 072_lotr_user_one
Revises: 071_user2_owner_35_36
Create Date: 2025-02-23

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '072_lotr_user_one'
down_revision = '071_user2_owner_35_36'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Update all concepts that belong to the "Lord of the Rings" topic to user_id = 1
    op.execute(sa.text("""
        UPDATE concept c
        SET user_id = 1
        FROM concept_topic ct
        JOIN topic t ON ct.topic_id = t.id
        WHERE ct.concept_id = c.id
          AND LOWER(TRIM(t.name)) = 'lord of the rings'
    """))


def downgrade() -> None:
    # Cannot reliably restore previous user_id; no-op.
    pass
