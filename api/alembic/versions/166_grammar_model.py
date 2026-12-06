"""Version grammar catalog/article/quiz by generating model.

Revision ID: 166_grammar_model
Revises: 165_grammar_question
Create Date: 2026-08-24
"""
from __future__ import annotations

import json
from datetime import datetime

import sqlalchemy as sa

from alembic import op

# pylint: disable=no-member

revision = "166_grammar_model"
down_revision = "165_grammar_question"
branch_labels = None
depends_on = None

_DEFAULT_MODEL = "gemini-2.5-pro"
_SETTING_KEY = "gemini_grammar_article_model"


def _backfill_model(bind) -> str:
    row = bind.execute(
        sa.text("SELECT value_json FROM app_setting WHERE key = :key"),
        {"key": _SETTING_KEY},
    ).first()
    if row is None or row[0] is None:
        return _DEFAULT_MODEL
    try:
        parsed = json.loads(row[0])
    except (TypeError, json.JSONDecodeError):
        return _DEFAULT_MODEL
    if isinstance(parsed, str) and parsed.strip():
        return parsed.strip()
    return _DEFAULT_MODEL


def upgrade() -> None:
    bind = op.get_bind()
    now = datetime.utcnow()
    model = _backfill_model(bind)

    op.add_column(
        "grammar_catalog",
        sa.Column("model", sa.String(length=128), nullable=True),
    )
    op.add_column(
        "grammar_catalog",
        sa.Column("time_inserted", sa.DateTime(), nullable=True),
    )
    op.add_column(
        "grammar_catalog",
        sa.Column("article_model", sa.String(length=128), nullable=True),
    )
    op.add_column(
        "grammar_catalog",
        sa.Column("article_time_inserted", sa.DateTime(), nullable=True),
    )
    op.add_column(
        "grammar_question",
        sa.Column("model", sa.String(length=128), nullable=True),
    )
    op.add_column(
        "grammar_question",
        sa.Column("time_inserted", sa.DateTime(), nullable=True),
    )

    op.execute(
        sa.text(
            "UPDATE grammar_catalog SET model = :model, time_inserted = :ts"
        ).bindparams(model=model, ts=now)
    )
    op.execute(
        sa.text(
            "UPDATE grammar_catalog SET article_model = :model, "
            "article_time_inserted = :ts "
            "WHERE text IS NOT NULL AND TRIM(text) != ''"
        ).bindparams(model=model, ts=now)
    )
    op.execute(
        sa.text(
            "UPDATE grammar_question SET model = :model, time_inserted = :ts"
        ).bindparams(model=model, ts=now)
    )

    op.alter_column(
        "grammar_catalog",
        "model",
        existing_type=sa.String(length=128),
        nullable=False,
    )
    op.alter_column(
        "grammar_catalog",
        "time_inserted",
        existing_type=sa.DateTime(),
        nullable=False,
    )
    op.alter_column(
        "grammar_question",
        "model",
        existing_type=sa.String(length=128),
        nullable=False,
    )
    op.alter_column(
        "grammar_question",
        "time_inserted",
        existing_type=sa.DateTime(),
        nullable=False,
    )

    op.create_index(
        op.f("ix_grammar_catalog_model"),
        "grammar_catalog",
        ["model"],
        unique=False,
    )
    op.drop_constraint(
        "uq_grammar_catalog_pair_name",
        "grammar_catalog",
        type_="unique",
    )
    op.create_unique_constraint(
        "uq_grammar_catalog_pair_name_model",
        "grammar_catalog",
        [
            "native_language_code",
            "learning_language_code",
            "name",
            "model",
        ],
    )

    op.create_table(
        "user_grammar_catalog",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("native_language_code", sa.String(length=2), nullable=False),
        sa.Column("learning_language_code", sa.String(length=2), nullable=False),
        sa.Column("model", sa.String(length=128), nullable=False),
        sa.Column("time_inserted", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["learning_language_code"], ["languages.code"]),
        sa.ForeignKeyConstraint(["native_language_code"], ["languages.code"]),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "user_id",
            "native_language_code",
            "learning_language_code",
            name="uq_user_grammar_catalog_user_pair",
        ),
    )
    op.create_index(
        op.f("ix_user_grammar_catalog_user_id"),
        "user_grammar_catalog",
        ["user_id"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index(
        op.f("ix_user_grammar_catalog_user_id"),
        table_name="user_grammar_catalog",
    )
    op.drop_table("user_grammar_catalog")
    op.drop_constraint(
        "uq_grammar_catalog_pair_name_model",
        "grammar_catalog",
        type_="unique",
    )
    op.create_unique_constraint(
        "uq_grammar_catalog_pair_name",
        "grammar_catalog",
        ["native_language_code", "learning_language_code", "name"],
    )
    op.drop_index(op.f("ix_grammar_catalog_model"), table_name="grammar_catalog")
    op.drop_column("grammar_question", "time_inserted")
    op.drop_column("grammar_question", "model")
    op.drop_column("grammar_catalog", "article_time_inserted")
    op.drop_column("grammar_catalog", "article_model")
    op.drop_column("grammar_catalog", "time_inserted")
    op.drop_column("grammar_catalog", "model")
