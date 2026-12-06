"""Replace grammar_feature anchor with direct grammar_catalog FK.

This migration drops the redundant `grammar_feature` table and recreates
`grammar_article` to reference `grammar_catalog` directly.

You chose `rebuild` mode, so existing `grammar_article` rows are deleted.

Also renames `grammar_catalog_lemma` to `grammar_tag` (indexes and constraints).
"""

import sqlalchemy as sa

from alembic import op

revision = "097_grammar_article_catalog_fk"
down_revision = "096_grammar_feat_article"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Since this is rebuild mode: old articles will be regenerated anyway.
    op.execute("DELETE FROM grammar_article")

    op.drop_table("grammar_article")
    op.drop_table("grammar_feature")

    op.create_table(
        "grammar_article",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("grammar_catalog_id", sa.Integer(), nullable=False),
        sa.Column("language_code", sa.String(length=2), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("text", sa.Text(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(),
            nullable=False,
            server_default=sa.text("CURRENT_TIMESTAMP"),
        ),
        sa.ForeignKeyConstraint(["grammar_catalog_id"], ["grammar_catalog.id"]),
        sa.ForeignKeyConstraint(["language_code"], ["languages.code"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "grammar_catalog_id",
            "language_code",
            name="uq_grammar_article_catalog_language",
        ),
    )

    op.create_index(
        op.f("ix_grammar_article_grammar_catalog_id"),
        "grammar_article",
        ["grammar_catalog_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_grammar_article_language_code"),
        "grammar_article",
        ["language_code"],
        unique=False,
    )

    # Rename grammar_catalog_lemma -> grammar_tag (indexes / constraints aligned with new name)
    op.rename_table("grammar_catalog_lemma", "grammar_tag")
    op.execute(
        "ALTER INDEX ix_grammar_catalog_lemma_lemma_id RENAME TO ix_grammar_tag_lemma_id"
    )
    op.execute(
        "ALTER TABLE grammar_tag RENAME CONSTRAINT grammar_catalog_lemma_pkey TO grammar_tag_pkey"
    )
    op.execute(
        "ALTER TABLE grammar_tag RENAME CONSTRAINT grammar_catalog_lemma_grammar_catalog_id_fkey "
        "TO grammar_tag_grammar_catalog_id_fkey"
    )
    op.execute(
        "ALTER TABLE grammar_tag RENAME CONSTRAINT grammar_catalog_lemma_lemma_id_fkey "
        "TO grammar_tag_lemma_id_fkey"
    )
    op.execute(
        "ALTER TABLE grammar_tag RENAME CONSTRAINT ck_grammar_catalog_lemma_confidence_score "
        "TO ck_grammar_tag_confidence_score"
    )


def downgrade() -> None:
    op.execute(
        "ALTER TABLE grammar_tag RENAME CONSTRAINT ck_grammar_tag_confidence_score "
        "TO ck_grammar_catalog_lemma_confidence_score"
    )
    op.execute(
        "ALTER TABLE grammar_tag RENAME CONSTRAINT grammar_tag_lemma_id_fkey "
        "TO grammar_catalog_lemma_lemma_id_fkey"
    )
    op.execute(
        "ALTER TABLE grammar_tag RENAME CONSTRAINT grammar_tag_grammar_catalog_id_fkey "
        "TO grammar_catalog_lemma_grammar_catalog_id_fkey"
    )
    op.execute(
        "ALTER TABLE grammar_tag RENAME CONSTRAINT grammar_tag_pkey TO grammar_catalog_lemma_pkey"
    )
    op.execute(
        "ALTER INDEX ix_grammar_tag_lemma_id RENAME TO ix_grammar_catalog_lemma_lemma_id"
    )
    op.rename_table("grammar_tag", "grammar_catalog_lemma")

    op.drop_table("grammar_article")

    op.create_table(
        "grammar_feature",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.PrimaryKeyConstraint("id"),
    )

    op.create_table(
        "grammar_article",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("grammar_feature_id", sa.Integer(), nullable=False),
        sa.Column("language_code", sa.String(length=2), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("text", sa.Text(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(),
            nullable=False,
            server_default=sa.text("CURRENT_TIMESTAMP"),
        ),
        sa.ForeignKeyConstraint(["grammar_feature_id"], ["grammar_feature.id"]),
        sa.ForeignKeyConstraint(["language_code"], ["languages.code"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "grammar_feature_id",
            "language_code",
            name="uq_grammar_article_feature_language",
        ),
    )

    op.create_index(
        op.f("ix_grammar_article_grammar_feature_id"),
        "grammar_article",
        ["grammar_feature_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_grammar_article_language_code"),
        "grammar_article",
        ["language_code"],
        unique=False,
    )

