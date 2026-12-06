"""Push notifications: user push prefs and user_device_token table

Revision ID: 075_push_prefs
Revises: 074_elvish
Create Date: 2025-02-26

"""
import sqlalchemy as sa

from alembic import op

revision = '075_push_prefs'
down_revision = '074_elvish'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # User push preference columns
    op.add_column('user', sa.Column('push_card_creation_enabled', sa.Boolean(), nullable=False, server_default=sa.false()))
    op.add_column('user', sa.Column('push_cards_due_enabled', sa.Boolean(), nullable=False, server_default=sa.false()))
    op.add_column('user', sa.Column('push_daily_reminder_enabled', sa.Boolean(), nullable=False, server_default=sa.false()))
    op.add_column('user', sa.Column('daily_reminder_minutes', sa.Integer(), nullable=False, server_default='480'))

    # user_device_token table
    op.create_table(
        'user_device_token',
        sa.Column('id', sa.Integer(), nullable=False),
        sa.Column('user_id', sa.Integer(), nullable=False),
        sa.Column('token', sa.String(), nullable=False),
        sa.Column('platform', sa.String(), nullable=False, server_default='android'),
        sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column('last_used_at', sa.DateTime(), nullable=True),
        sa.PrimaryKeyConstraint('id'),
        sa.ForeignKeyConstraint(['user_id'], ['user.id'], ondelete='CASCADE'),
    )
    op.create_index('ix_user_device_token_token', 'user_device_token', ['token'], unique=True)
    op.create_index('ix_user_device_token_user_id', 'user_device_token', ['user_id'])


def downgrade() -> None:
    op.drop_index('ix_user_device_token_user_id', table_name='user_device_token')
    op.drop_index('ix_user_device_token_token', table_name='user_device_token')
    op.drop_table('user_device_token')
    op.drop_column('user', 'daily_reminder_minutes')
    op.drop_column('user', 'push_daily_reminder_enabled')
    op.drop_column('user', 'push_cards_due_enabled')
    op.drop_column('user', 'push_card_creation_enabled')
