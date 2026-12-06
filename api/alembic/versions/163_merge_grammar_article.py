"""Fold grammar_article into grammar_catalog (1:1 after pair catalogs).

Revision ID: 163_merge_grammar_article
Revises: 162_grammar_catalog_pair
Create Date: 2026-08-20

Catalog rows already are a native–learning pair. Copy title/text/lede onto
grammar_catalog, remap user_grammar / read events to catalog ids, drop
grammar_article.
"""
import sqlalchemy as sa

from alembic import op

# pylint: disable=no-member

revision = "163_merge_grammar_article"
down_revision = "162_grammar_catalog_pair"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    is_pg = bind.dialect.name == "postgresql"

    op.add_column("grammar_catalog", sa.Column("title", sa.Text(), nullable=True))
    op.add_column("grammar_catalog", sa.Column("article_description", sa.Text(), nullable=True))
    op.add_column("grammar_catalog", sa.Column("text", sa.Text(), nullable=True))

    if is_pg:
        op.execute(
            sa.text(
                """
                UPDATE grammar_catalog AS c
                SET
                    title = a.title,
                    article_description = a.description,
                    text = a.text
                FROM grammar_article AS a
                WHERE a.grammar_catalog_id = c.id
                  AND a.language_code = c.native_language_code
                """
            )
        )
        op.execute(
            sa.text(
                """
                UPDATE grammar_catalog AS c
                SET
                    title = a.title,
                    article_description = a.description,
                    text = a.text
                FROM grammar_article AS a
                WHERE a.grammar_catalog_id = c.id
                  AND c.text IS NULL
                """
            )
        )
    else:
        op.execute(
            sa.text(
                """
                UPDATE grammar_catalog
                SET
                    title = (
                        SELECT a.title FROM grammar_article AS a
                        WHERE a.grammar_catalog_id = grammar_catalog.id
                          AND a.language_code = grammar_catalog.native_language_code
                        LIMIT 1
                    ),
                    article_description = (
                        SELECT a.description FROM grammar_article AS a
                        WHERE a.grammar_catalog_id = grammar_catalog.id
                          AND a.language_code = grammar_catalog.native_language_code
                        LIMIT 1
                    ),
                    text = (
                        SELECT a.text FROM grammar_article AS a
                        WHERE a.grammar_catalog_id = grammar_catalog.id
                          AND a.language_code = grammar_catalog.native_language_code
                        LIMIT 1
                    )
                """
            )
        )

    op.add_column("user_grammar", sa.Column("grammar_catalog_id", sa.Integer(), nullable=True))
    op.add_column(
        "user_grammar_read_event",
        sa.Column("grammar_catalog_id", sa.Integer(), nullable=True),
    )

    if is_pg:
        op.execute(
            sa.text(
                """
                UPDATE user_grammar AS ug
                SET grammar_catalog_id = a.grammar_catalog_id
                FROM grammar_article AS a
                WHERE ug.grammar_article_id = a.id
                """
            )
        )
        op.execute(
            sa.text(
                """
                UPDATE user_grammar_read_event AS e
                SET grammar_catalog_id = a.grammar_catalog_id
                FROM grammar_article AS a
                WHERE e.grammar_article_id = a.id
                """
            )
        )
    else:
        op.execute(
            sa.text(
                """
                UPDATE user_grammar
                SET grammar_catalog_id = (
                    SELECT a.grammar_catalog_id FROM grammar_article AS a
                    WHERE a.id = user_grammar.grammar_article_id
                )
                """
            )
        )
        op.execute(
            sa.text(
                """
                UPDATE user_grammar_read_event
                SET grammar_catalog_id = (
                    SELECT a.grammar_catalog_id FROM grammar_article AS a
                    WHERE a.id = user_grammar_read_event.grammar_article_id
                )
                """
            )
        )

    op.execute(sa.text("DELETE FROM user_grammar WHERE grammar_catalog_id IS NULL"))
    op.execute(sa.text("DELETE FROM user_grammar_read_event WHERE grammar_catalog_id IS NULL"))

    op.drop_constraint("uq_user_grammar_user_article", "user_grammar", type_="unique")
    if is_pg:
        op.execute(
            sa.text(
                """
                DELETE FROM user_grammar ug
                WHERE ug.id NOT IN (
                    SELECT DISTINCT ON (user_id, grammar_catalog_id) id
                    FROM user_grammar
                    ORDER BY user_id, grammar_catalog_id, is_favorite DESC,
                             total_read_seconds DESC, id
                )
                """
            )
        )
    else:
        op.execute(
            sa.text(
                """
                DELETE FROM user_grammar
                WHERE id NOT IN (
                    SELECT MIN(id) FROM user_grammar
                    GROUP BY user_id, grammar_catalog_id
                )
                """
            )
        )

    op.alter_column("user_grammar", "grammar_catalog_id", existing_type=sa.Integer(), nullable=False)
    op.alter_column(
        "user_grammar_read_event",
        "grammar_catalog_id",
        existing_type=sa.Integer(),
        nullable=False,
    )

    op.drop_index(op.f("ix_user_grammar_grammar_article_id"), table_name="user_grammar")
    op.drop_index(
        op.f("ix_user_grammar_read_event_grammar_article_id"),
        table_name="user_grammar_read_event",
    )
    op.drop_constraint("user_grammar_grammar_article_id_fkey", "user_grammar", type_="foreignkey")
    op.drop_constraint(
        "user_grammar_read_event_grammar_article_id_fkey",
        "user_grammar_read_event",
        type_="foreignkey",
    )
    op.drop_column("user_grammar", "grammar_article_id")
    op.drop_column("user_grammar_read_event", "grammar_article_id")

    op.create_foreign_key(
        "user_grammar_grammar_catalog_id_fkey",
        "user_grammar",
        "grammar_catalog",
        ["grammar_catalog_id"],
        ["id"],
    )
    op.create_foreign_key(
        "user_grammar_read_event_grammar_catalog_id_fkey",
        "user_grammar_read_event",
        "grammar_catalog",
        ["grammar_catalog_id"],
        ["id"],
    )
    op.create_index(
        op.f("ix_user_grammar_grammar_catalog_id"),
        "user_grammar",
        ["grammar_catalog_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_grammar_read_event_grammar_catalog_id"),
        "user_grammar_read_event",
        ["grammar_catalog_id"],
        unique=False,
    )
    op.create_unique_constraint(
        "uq_user_grammar_user_catalog",
        "user_grammar",
        ["user_id", "grammar_catalog_id"],
    )

    op.drop_table("grammar_article")


def downgrade() -> None:
    bind = op.get_bind()
    is_pg = bind.dialect.name == "postgresql"

    op.create_table(
        "grammar_article",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("grammar_catalog_id", sa.Integer(), nullable=False),
        sa.Column("language_code", sa.String(length=2), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("title", sa.Text(), nullable=False),
        sa.Column("text", sa.Text(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["grammar_catalog_id"], ["grammar_catalog.id"]),
        sa.ForeignKeyConstraint(["language_code"], ["languages.code"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "grammar_catalog_id",
            "language_code",
            name="uq_grammar_article_catalog_language",
        ),
    )

    if is_pg:
        op.execute(
            sa.text(
                """
                INSERT INTO grammar_article (
                    grammar_catalog_id, language_code, description, title, text, created_at
                )
                SELECT
                    c.id,
                    c.native_language_code,
                    COALESCE(c.article_description, c.description),
                    COALESCE(c.title, ''),
                    COALESCE(c.text, ''),
                    NOW() AT TIME ZONE 'utc'
                FROM grammar_catalog AS c
                WHERE c.text IS NOT NULL AND btrim(c.text) <> ''
                """
            )
        )
    else:
        op.execute(
            sa.text(
                """
                INSERT INTO grammar_article (
                    grammar_catalog_id, language_code, description, title, text, created_at
                )
                SELECT
                    c.id,
                    c.native_language_code,
                    COALESCE(c.article_description, c.description),
                    COALESCE(c.title, ''),
                    COALESCE(c.text, ''),
                    CURRENT_TIMESTAMP
                FROM grammar_catalog AS c
                WHERE c.text IS NOT NULL AND trim(c.text) <> ''
                """
            )
        )

    op.add_column("user_grammar", sa.Column("grammar_article_id", sa.Integer(), nullable=True))
    op.add_column(
        "user_grammar_read_event",
        sa.Column("grammar_article_id", sa.Integer(), nullable=True),
    )
    if is_pg:
        op.execute(
            sa.text(
                """
                UPDATE user_grammar AS ug
                SET grammar_article_id = a.id
                FROM grammar_article AS a
                WHERE a.grammar_catalog_id = ug.grammar_catalog_id
                """
            )
        )
        op.execute(
            sa.text(
                """
                UPDATE user_grammar_read_event AS e
                SET grammar_article_id = a.id
                FROM grammar_article AS a
                WHERE a.grammar_catalog_id = e.grammar_catalog_id
                """
            )
        )
    else:
        op.execute(
            sa.text(
                """
                UPDATE user_grammar
                SET grammar_article_id = (
                    SELECT a.id FROM grammar_article AS a
                    WHERE a.grammar_catalog_id = user_grammar.grammar_catalog_id
                    LIMIT 1
                )
                """
            )
        )
        op.execute(
            sa.text(
                """
                UPDATE user_grammar_read_event
                SET grammar_article_id = (
                    SELECT a.id FROM grammar_article AS a
                    WHERE a.grammar_catalog_id = user_grammar_read_event.grammar_catalog_id
                    LIMIT 1
                )
                """
            )
        )

    op.execute(sa.text("DELETE FROM user_grammar WHERE grammar_article_id IS NULL"))
    op.execute(sa.text("DELETE FROM user_grammar_read_event WHERE grammar_article_id IS NULL"))

    op.drop_constraint("uq_user_grammar_user_catalog", "user_grammar", type_="unique")
    op.drop_constraint("user_grammar_grammar_catalog_id_fkey", "user_grammar", type_="foreignkey")
    op.drop_constraint(
        "user_grammar_read_event_grammar_catalog_id_fkey",
        "user_grammar_read_event",
        type_="foreignkey",
    )
    op.drop_index(op.f("ix_user_grammar_grammar_catalog_id"), table_name="user_grammar")
    op.drop_index(
        op.f("ix_user_grammar_read_event_grammar_catalog_id"),
        table_name="user_grammar_read_event",
    )
    op.drop_column("user_grammar", "grammar_catalog_id")
    op.drop_column("user_grammar_read_event", "grammar_catalog_id")

    op.alter_column("user_grammar", "grammar_article_id", existing_type=sa.Integer(), nullable=False)
    op.alter_column(
        "user_grammar_read_event",
        "grammar_article_id",
        existing_type=sa.Integer(),
        nullable=False,
    )
    op.create_foreign_key(
        "user_grammar_grammar_article_id_fkey",
        "user_grammar",
        "grammar_article",
        ["grammar_article_id"],
        ["id"],
    )
    op.create_foreign_key(
        "user_grammar_read_event_grammar_article_id_fkey",
        "user_grammar_read_event",
        "grammar_article",
        ["grammar_article_id"],
        ["id"],
    )
    op.create_index(
        op.f("ix_user_grammar_grammar_article_id"),
        "user_grammar",
        ["grammar_article_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_grammar_read_event_grammar_article_id"),
        "user_grammar_read_event",
        ["grammar_article_id"],
        unique=False,
    )
    op.create_unique_constraint(
        "uq_user_grammar_user_article",
        "user_grammar",
        ["user_id", "grammar_article_id"],
    )

    op.drop_column("grammar_catalog", "text")
    op.drop_column("grammar_catalog", "article_description")
    op.drop_column("grammar_catalog", "title")
