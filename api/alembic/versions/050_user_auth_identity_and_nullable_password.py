"""Add user_auth_identity table and make user.password nullable

Revision ID: 050_user_auth_identity
Revises: 049_add_concept_attribution
Create Date: 2025-02-11

"""
import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision = '050_user_auth_identity'
down_revision = '049_add_concept_attribution'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Create user_auth_identity table
    op.create_table(
        'user_auth_identity',
        sa.Column('id', sa.Integer(), nullable=False),
        sa.Column('user_id', sa.Integer(), nullable=False),
        sa.Column('provider', sa.String(), nullable=False),
        sa.Column('provider_user_id', sa.String(), nullable=False),
        sa.Column('email', sa.String(), nullable=True),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['user.id'], ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('provider', 'provider_user_id', name='uq_user_auth_identity_provider_provider_user_id'),
    )
    op.create_index(op.f('ix_user_auth_identity_provider'), 'user_auth_identity', ['provider'], unique=False)
    op.create_index(op.f('ix_user_auth_identity_provider_user_id'), 'user_auth_identity', ['provider_user_id'], unique=False)
    op.create_index(op.f('ix_user_auth_identity_user_id'), 'user_auth_identity', ['user_id'], unique=False)

    # Backfill: one password identity per existing user
    conn = op.get_bind()
    conn.execute(
        sa.text(
            'INSERT INTO user_auth_identity (user_id, provider, provider_user_id, created_at) '
            'SELECT id, \'password\', CAST(id AS VARCHAR), NOW() FROM "user"'
        )
    )

    # Make user.password nullable
    op.alter_column(
        'user',
        'password',
        existing_type=sa.String(),
        nullable=True,
    )


def downgrade() -> None:
    op.alter_column(
        'user',
        'password',
        existing_type=sa.String(),
        nullable=False,
    )
    op.drop_index(op.f('ix_user_auth_identity_user_id'), table_name='user_auth_identity')
    op.drop_index(op.f('ix_user_auth_identity_provider_user_id'), table_name='user_auth_identity')
    op.drop_index(op.f('ix_user_auth_identity_provider'), table_name='user_auth_identity')
    op.drop_table('user_auth_identity')
