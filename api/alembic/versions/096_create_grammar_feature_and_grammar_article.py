"""Create grammar_feature and grammar_article tables

Revision ID: 096_grammar_feat_article
Revises: 095_grammar_catalog_lemma
Create Date: 2026-03-30

"""
import sqlalchemy as sa

from alembic import op

revision = '096_grammar_feat_article'
down_revision = '095_grammar_catalog_lemma'
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        'grammar_feature',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_table(
        'grammar_article',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('grammar_feature_id', sa.Integer(), nullable=False),
        sa.Column('language_code', sa.String(length=2), nullable=False),
        sa.Column('description', sa.Text(), nullable=False),
        sa.Column('text', sa.Text(), nullable=False),
        sa.Column(
            'created_at',
            sa.DateTime(),
            nullable=False,
            server_default=sa.text('CURRENT_TIMESTAMP'),
        ),
        sa.ForeignKeyConstraint(['grammar_feature_id'], ['grammar_feature.id'], ),
        sa.ForeignKeyConstraint(['language_code'], ['languages.code'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint(
            'grammar_feature_id',
            'language_code',
            name='uq_grammar_article_feature_language',
        ),
    )
    op.create_index(
        op.f('ix_grammar_article_grammar_feature_id'),
        'grammar_article',
        ['grammar_feature_id'],
        unique=False,
    )
    op.create_index(
        op.f('ix_grammar_article_language_code'),
        'grammar_article',
        ['language_code'],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(op.f('ix_grammar_article_language_code'), table_name='grammar_article')
    op.drop_index(op.f('ix_grammar_article_grammar_feature_id'), table_name='grammar_article')
    op.drop_table('grammar_article')
    op.drop_table('grammar_feature')
