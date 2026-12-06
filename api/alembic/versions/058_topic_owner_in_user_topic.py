"""Topic owner in user_topic: add owner column, migrate data, drop topic.created_by_user_id

Revision ID: 058_topic_owner_in_user_topic
Revises: 057_user_topic_count_indexes
Create Date: 2025-02-20

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '058_topic_owner_in_user_topic'
down_revision = '057_user_topic_count_indexes'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # 1. Add owner column to user_topic (NOT NULL, default false)
    op.add_column(
        'user_topic',
        sa.Column('owner', sa.Boolean(), nullable=False, server_default='false'),
    )

    # 2. Migrate ownership: set owner=true for existing (created_by_user_id, topic_id) pairs
    # 2a. UPDATE existing user_topic rows where (user_id, topic_id) matches a topic's creator
    op.execute(sa.text("""
        UPDATE user_topic ut
        SET owner = true
        FROM topic t
        WHERE ut.topic_id = t.id
          AND ut.user_id = t.created_by_user_id
    """))

    # 2b. INSERT user_topic rows for topic creators who don't have a row yet
    op.execute(sa.text("""
        INSERT INTO user_topic (user_id, topic_id, owner, liked, subscribed, shared)
        SELECT t.created_by_user_id, t.id, true, false, false, false
        FROM topic t
        WHERE NOT EXISTS (
            SELECT 1 FROM user_topic ut
            WHERE ut.user_id = t.created_by_user_id AND ut.topic_id = t.id
        )
    """))

    # 3. Drop unique index on topic (created_by_user_id, icon)
    op.drop_index('uq_topic_created_by_user_id_icon', table_name='topic')

    # 4. Drop FK and column created_by_user_id from topic
    connection = op.get_bind()
    result = connection.execute(sa.text("""
        SELECT tc.constraint_name
        FROM information_schema.table_constraints tc
        JOIN information_schema.key_column_usage kcu
          ON tc.constraint_name = kcu.constraint_name AND tc.table_schema = kcu.table_schema
        WHERE tc.constraint_type = 'FOREIGN KEY'
          AND tc.table_name = 'topic'
          AND kcu.column_name = 'created_by_user_id'
    """))
    row = result.fetchone()
    if row:
        op.drop_constraint(row[0], 'topic', type_='foreignkey')
    op.drop_column('topic', 'created_by_user_id')


def downgrade() -> None:
    # 1. Add created_by_user_id back to topic (nullable first)
    op.add_column(
        'topic',
        sa.Column('created_by_user_id', sa.Integer(), nullable=True),
    )

    # 2. Populate from first owner in user_topic (min user_id per topic where owner=true)
    op.execute(sa.text("""
        UPDATE topic t
        SET created_by_user_id = (
            SELECT ut.user_id FROM user_topic ut
            WHERE ut.topic_id = t.id AND ut.owner = true
            ORDER BY ut.user_id ASC
            LIMIT 1
        )
    """))

    op.alter_column(
        'topic', 'created_by_user_id',
        nullable=False,
    )
    op.create_foreign_key(
        'fk_topic_created_by_user_id', 'topic', 'user',
        ['created_by_user_id'], ['id'],
    )

    # 3. Recreate unique index
    op.create_index(
        'uq_topic_created_by_user_id_icon',
        'topic',
        ['created_by_user_id', 'icon'],
        unique=True,
        postgresql_where=sa.text('icon IS NOT NULL'),
    )

    # 4. Drop owner column from user_topic
    op.drop_column('user_topic', 'owner')
