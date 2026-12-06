"""Create grammar_breakdown table

Revision ID: 091_grammar_breakdown
Revises: 090_subscription_revoked_at
Create Date: 2025-03-04

"""
import sqlalchemy as sa

from alembic import op

revision = '091_grammar_breakdown'
down_revision = '090_subscription_revoked_at'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        'grammar_breakdown',
        sa.Column('id', sa.Integer(), nullable=False),
        sa.Column('lemma_id', sa.Integer(), nullable=False),
        sa.Column('explanation_language_code', sa.String(length=2), nullable=False),
        sa.Column('explanation', sa.Text(), nullable=False),
        sa.ForeignKeyConstraint(['explanation_language_code'], ['languages.code'], ),
        sa.ForeignKeyConstraint(['lemma_id'], ['lemma.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('lemma_id', 'explanation_language_code', name='uq_grammar_breakdown_lemma_explanation_lang'),
    )
    op.create_index(op.f('ix_grammar_breakdown_lemma_id'), 'grammar_breakdown', ['lemma_id'], unique=False)
    op.create_index(op.f('ix_grammar_breakdown_explanation_language_code'), 'grammar_breakdown', ['explanation_language_code'], unique=False)


def downgrade() -> None:
    op.drop_index(op.f('ix_grammar_breakdown_explanation_language_code'), table_name='grammar_breakdown')
    op.drop_index(op.f('ix_grammar_breakdown_lemma_id'), table_name='grammar_breakdown')
    op.drop_table('grammar_breakdown')
