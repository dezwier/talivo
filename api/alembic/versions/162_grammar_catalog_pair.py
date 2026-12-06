"""Bind grammar_catalog rows to a native–learning pair.

Revision ID: 162_grammar_catalog_pair
Revises: 161_cefr_lemmas_word
Create Date: 2026-08-20

Existing learning-language catalogs become English-native rows (matching
en-{learning}.yaml). Catalogs that already have articles in other natives
are cloned; those articles and tags are re-pointed / copied onto the clone.
"""
import sqlalchemy as sa

from alembic import op

# pylint: disable=no-member

revision = "162_grammar_catalog_pair"
down_revision = "161_cefr_lemmas_word"
branch_labels = None
depends_on = None

_DEFAULT_NATIVE = "en"


def upgrade() -> None:
    bind = op.get_bind()
    is_pg = bind.dialect.name == "postgresql"

    if is_pg:
        op.drop_index(
            "uq_grammar_tag_one_primary_per_lemma",
            table_name="grammar_tag",
        )

    op.drop_constraint(
        "uq_grammar_catalog_language_code_name",
        "grammar_catalog",
        type_="unique",
    )
    op.alter_column(
        "grammar_catalog",
        "language_code",
        new_column_name="learning_language_code",
        existing_type=sa.String(length=2),
        existing_nullable=False,
    )
    op.execute(
        sa.text(
            "ALTER INDEX IF EXISTS ix_grammar_catalog_language_code "
            "RENAME TO ix_grammar_catalog_learning_language_code"
        )
    )

    op.add_column(
        "grammar_catalog",
        sa.Column("native_language_code", sa.String(length=2), nullable=True),
    )
    op.create_foreign_key(
        "grammar_catalog_native_language_code_fkey",
        "grammar_catalog",
        "languages",
        ["native_language_code"],
        ["code"],
    )
    op.create_index(
        op.f("ix_grammar_catalog_native_language_code"),
        "grammar_catalog",
        ["native_language_code"],
        unique=False,
    )

    op.execute(
        sa.text(
            "UPDATE grammar_catalog SET native_language_code = :native"
        ).bindparams(native=_DEFAULT_NATIVE)
    )

    catalogs = list(
        bind.execute(
            sa.text(
                "SELECT id, learning_language_code, name, step, description, example, cefr "
                "FROM grammar_catalog"
            )
        )
    )
    for cat in catalogs:
        old_id = int(cat[0])
        learning = str(cat[1])
        name = cat[2]
        step = cat[3]
        description = cat[4]
        example = cat[5]
        cefr = cat[6]
        natives = [
            str(row[0]).strip().lower()
            for row in bind.execute(
                sa.text(
                    "SELECT DISTINCT language_code FROM grammar_article "
                    "WHERE grammar_catalog_id = :cid"
                ),
                {"cid": old_id},
            )
            if row[0]
        ]
        for native in natives:
            if native == _DEFAULT_NATIVE:
                continue
            new_id = bind.execute(
                sa.text(
                    "INSERT INTO grammar_catalog ("
                    "native_language_code, learning_language_code, name, step, "
                    "description, example, cefr"
                    ") VALUES ("
                    ":native, :learning, :name, :step, :description, :example, :cefr"
                    ") RETURNING id"
                ),
                {
                    "native": native,
                    "learning": learning,
                    "name": name,
                    "step": step,
                    "description": description,
                    "example": example,
                    "cefr": cefr,
                },
            ).scalar()
            bind.execute(
                sa.text(
                    "UPDATE grammar_article SET grammar_catalog_id = :new_id "
                    "WHERE grammar_catalog_id = :old_id AND language_code = :native"
                ),
                {"new_id": int(new_id), "old_id": old_id, "native": native},
            )
            bind.execute(
                sa.text(
                    "INSERT INTO grammar_tag ("
                    "grammar_catalog_id, lemma_id, confidence_score, is_primary, created_at"
                    ") SELECT :new_id, lemma_id, confidence_score, is_primary, created_at "
                    "FROM grammar_tag WHERE grammar_catalog_id = :old_id"
                ),
                {"new_id": int(new_id), "old_id": old_id},
            )

    op.alter_column(
        "grammar_catalog",
        "native_language_code",
        existing_type=sa.String(length=2),
        nullable=False,
    )
    op.create_unique_constraint(
        "uq_grammar_catalog_pair_name",
        "grammar_catalog",
        ["native_language_code", "learning_language_code", "name"],
    )

    op.add_column(
        "grammar_tag",
        sa.Column("native_language_code", sa.String(length=2), nullable=True),
    )
    op.add_column(
        "grammar_tag",
        sa.Column("learning_language_code", sa.String(length=2), nullable=True),
    )
    op.execute(
        sa.text(
            "UPDATE grammar_tag AS t SET "
            "native_language_code = c.native_language_code, "
            "learning_language_code = c.learning_language_code "
            "FROM grammar_catalog AS c "
            "WHERE t.grammar_catalog_id = c.id"
        )
    )
    op.alter_column(
        "grammar_tag",
        "native_language_code",
        existing_type=sa.String(length=2),
        nullable=False,
    )
    op.alter_column(
        "grammar_tag",
        "learning_language_code",
        existing_type=sa.String(length=2),
        nullable=False,
    )
    op.create_foreign_key(
        "grammar_tag_native_language_code_fkey",
        "grammar_tag",
        "languages",
        ["native_language_code"],
        ["code"],
    )
    op.create_foreign_key(
        "grammar_tag_learning_language_code_fkey",
        "grammar_tag",
        "languages",
        ["learning_language_code"],
        ["code"],
    )
    op.create_index(
        op.f("ix_grammar_tag_native_language_code"),
        "grammar_tag",
        ["native_language_code"],
        unique=False,
    )
    op.create_index(
        op.f("ix_grammar_tag_learning_language_code"),
        "grammar_tag",
        ["learning_language_code"],
        unique=False,
    )
    if is_pg:
        op.create_index(
            "uq_grammar_tag_one_primary_per_pair",
            "grammar_tag",
            ["lemma_id", "native_language_code", "learning_language_code"],
            unique=True,
            postgresql_where=sa.text("is_primary"),
        )


def downgrade() -> None:
    bind = op.get_bind()
    is_pg = bind.dialect.name == "postgresql"

    if is_pg:
        op.drop_index(
            "uq_grammar_tag_one_primary_per_pair",
            table_name="grammar_tag",
        )

    # Re-point non-English articles onto the English-native catalog of the
    # same learning language + name, then drop the extra pair rows.
    bind.execute(
        sa.text(
            "UPDATE grammar_article AS a SET grammar_catalog_id = en.id "
            "FROM grammar_catalog AS src "
            "JOIN grammar_catalog AS en ON "
            "en.learning_language_code = src.learning_language_code "
            "AND en.name = src.name "
            "AND en.native_language_code = :native "
            "WHERE a.grammar_catalog_id = src.id "
            "AND src.native_language_code <> :native"
        ).bindparams(native=_DEFAULT_NATIVE)
    )
    bind.execute(
        sa.text(
            "DELETE FROM grammar_tag WHERE grammar_catalog_id IN ("
            "SELECT id FROM grammar_catalog WHERE native_language_code <> :native"
            ")"
        ).bindparams(native=_DEFAULT_NATIVE)
    )
    bind.execute(
        sa.text(
            "DELETE FROM grammar_catalog WHERE native_language_code <> :native"
        ).bindparams(native=_DEFAULT_NATIVE)
    )

    op.drop_constraint(
        "grammar_tag_native_language_code_fkey",
        "grammar_tag",
        type_="foreignkey",
    )
    op.drop_constraint(
        "grammar_tag_learning_language_code_fkey",
        "grammar_tag",
        type_="foreignkey",
    )
    op.drop_index(
        op.f("ix_grammar_tag_native_language_code"),
        table_name="grammar_tag",
    )
    op.drop_index(
        op.f("ix_grammar_tag_learning_language_code"),
        table_name="grammar_tag",
    )
    op.drop_column("grammar_tag", "native_language_code")
    op.drop_column("grammar_tag", "learning_language_code")

    if is_pg:
        op.create_index(
            "uq_grammar_tag_one_primary_per_lemma",
            "grammar_tag",
            ["lemma_id"],
            unique=True,
            postgresql_where=sa.text("is_primary"),
        )

    op.drop_constraint(
        "uq_grammar_catalog_pair_name",
        "grammar_catalog",
        type_="unique",
    )
    op.drop_constraint(
        "grammar_catalog_native_language_code_fkey",
        "grammar_catalog",
        type_="foreignkey",
    )
    op.drop_index(
        op.f("ix_grammar_catalog_native_language_code"),
        table_name="grammar_catalog",
    )
    op.drop_column("grammar_catalog", "native_language_code")
    op.execute(
        sa.text(
            "ALTER INDEX IF EXISTS ix_grammar_catalog_learning_language_code "
            "RENAME TO ix_grammar_catalog_language_code"
        )
    )
    op.alter_column(
        "grammar_catalog",
        "learning_language_code",
        new_column_name="language_code",
        existing_type=sa.String(length=2),
        existing_nullable=False,
    )
    op.create_unique_constraint(
        "uq_grammar_catalog_language_code_name",
        "grammar_catalog",
        ["language_code", "name"],
    )
