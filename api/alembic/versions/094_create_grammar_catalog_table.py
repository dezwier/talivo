"""Create grammar_catalog table for per-language grammar point YAML imports

Revision ID: 094_grammar_catalog
Revises: 093_last_known_due_cards
Create Date: 2026-03-29

"""
import sqlalchemy as sa

from alembic import op

revision = '094_grammar_catalog'
down_revision = '093_last_known_due_cards'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        'grammar_catalog',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('language_code', sa.String(length=2), nullable=False),
        sa.Column('name', sa.Text(), nullable=False),
        sa.Column('description', sa.Text(), nullable=False),
        sa.Column('example', sa.Text(), nullable=False),
        sa.Column('cefr', sa.String(length=4), nullable=False),
        sa.ForeignKeyConstraint(['language_code'], ['languages.code'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('language_code', 'name', name='uq_grammar_catalog_language_code_name'),
    )
    op.create_index(
        op.f('ix_grammar_catalog_language_code'),
        'grammar_catalog',
        ['language_code'],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(op.f('ix_grammar_catalog_language_code'), table_name='grammar_catalog')
    op.drop_table('grammar_catalog')
