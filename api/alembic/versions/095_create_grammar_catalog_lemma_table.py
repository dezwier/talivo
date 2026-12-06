"""Create grammar_catalog_lemma link table (catalog entry <-> lemma)

Revision ID: 095_grammar_catalog_lemma
Revises: 094_grammar_catalog
Create Date: 2026-03-29

"""
import sqlalchemy as sa

from alembic import op

revision = '095_grammar_catalog_lemma'
down_revision = '094_grammar_catalog'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        'grammar_catalog_lemma',
        sa.Column('grammar_catalog_id', sa.Integer(), nullable=False),
        sa.Column('lemma_id', sa.Integer(), nullable=False),
        sa.Column('confidence_score', sa.Float(), nullable=False),
        sa.Column(
            'created_at',
            sa.DateTime(),
            nullable=False,
            server_default=sa.text('CURRENT_TIMESTAMP'),
        ),
        sa.ForeignKeyConstraint(['grammar_catalog_id'], ['grammar_catalog.id'], ),
        sa.ForeignKeyConstraint(['lemma_id'], ['lemma.id'], ),
        sa.PrimaryKeyConstraint('grammar_catalog_id', 'lemma_id'),
    )
    op.create_check_constraint(
        'ck_grammar_catalog_lemma_confidence_score',
        'grammar_catalog_lemma',
        'confidence_score >= 0 AND confidence_score <= 1',
    )
    op.create_index(
        op.f('ix_grammar_catalog_lemma_lemma_id'),
        'grammar_catalog_lemma',
        ['lemma_id'],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(op.f('ix_grammar_catalog_lemma_lemma_id'), table_name='grammar_catalog_lemma')
    op.drop_constraint(
        'ck_grammar_catalog_lemma_confidence_score',
        'grammar_catalog_lemma',
        type_='check',
    )
    op.drop_table('grammar_catalog_lemma')
