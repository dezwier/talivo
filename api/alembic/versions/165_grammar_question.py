"""Split grammar_catalog.quiz into grammar_question plus quiz_weight.

Revision ID: 165_grammar_question
Revises: 164_grammar_catalog_quiz
Create Date: 2026-08-23
"""
from __future__ import annotations

import json
from typing import Any

import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

from alembic import op

# pylint: disable=no-member

revision = "165_grammar_question"
down_revision = "164_grammar_catalog_quiz"
branch_labels = None
depends_on = None

_PAYLOAD_KEYS = ("choices", "correct_id", "pairs", "tokens", "correct")


def _json_type(bind) -> sa.types.TypeEngine:
    return JSONB() if bind.dialect.name == "postgresql" else sa.JSON()


def _as_dict(raw: object) -> dict[str, Any] | None:
    if isinstance(raw, dict):
        return raw
    if isinstance(raw, str) and raw.strip():
        try:
            parsed = json.loads(raw)
        except json.JSONDecodeError:
            return None
        return parsed if isinstance(parsed, dict) else None
    return None


def _payload_from_question(item: dict[str, Any]) -> dict[str, Any]:
    return {key: item[key] for key in _PAYLOAD_KEYS if key in item}


def upgrade() -> None:
    bind = op.get_bind()
    json_type = _json_type(bind)

    op.add_column(
        "grammar_catalog",
        sa.Column("quiz_weight", sa.String(length=16), nullable=True),
    )
    op.create_table(
        "grammar_question",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("grammar_catalog_id", sa.Integer(), nullable=False),
        sa.Column("slug", sa.String(length=128), nullable=False),
        sa.Column("sort_order", sa.Integer(), nullable=False),
        sa.Column("chapter", sa.Integer(), nullable=False),
        sa.Column("type", sa.String(length=16), nullable=False),
        sa.Column("prompt", sa.Text(), nullable=False),
        sa.Column("explain", sa.Text(), nullable=False, server_default=""),
        sa.Column("payload", json_type, nullable=False),
        sa.ForeignKeyConstraint(["grammar_catalog_id"], ["grammar_catalog.id"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "grammar_catalog_id",
            "slug",
            name="uq_grammar_question_catalog_slug",
        ),
    )
    op.create_index(
        op.f("ix_grammar_question_grammar_catalog_id"),
        "grammar_question",
        ["grammar_catalog_id"],
        unique=False,
    )
    op.create_table(
        "user_grammar_question",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("grammar_question_id", sa.Integer(), nullable=False),
        sa.Column("succeeded", sa.Boolean(), nullable=False),
        sa.Column("answered_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["grammar_question_id"], ["grammar_question.id"]),
        sa.ForeignKeyConstraint(["user_id"], ["user.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_user_grammar_question_user_id"),
        "user_grammar_question",
        ["user_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_grammar_question_grammar_question_id"),
        "user_grammar_question",
        ["grammar_question_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_user_grammar_question_answered_at"),
        "user_grammar_question",
        ["answered_at"],
        unique=False,
    )

    rows = bind.execute(sa.text("SELECT id, quiz FROM grammar_catalog WHERE quiz IS NOT NULL"))
    payload_sql = (
        "CAST(:payload AS jsonb)"
        if bind.dialect.name == "postgresql"
        else ":payload"
    )
    insert_question = sa.text(
        f"""
        INSERT INTO grammar_question (
            grammar_catalog_id, slug, sort_order, chapter, type, prompt, explain, payload
        ) VALUES (
            :grammar_catalog_id, :slug, :sort_order, :chapter, :type, :prompt, :explain, {payload_sql}
        )
        """
    )
    update_weight = sa.text(
        "UPDATE grammar_catalog SET quiz_weight = :quiz_weight WHERE id = :id"
    )
    for catalog_id, quiz_raw in rows:
        quiz = _as_dict(quiz_raw)
        if quiz is None:
            continue
        weight = str(quiz.get("weight") or "standard").strip().lower() or "standard"
        bind.execute(update_weight, {"quiz_weight": weight, "id": catalog_id})
        questions = quiz.get("questions")
        if not isinstance(questions, list):
            continue
        for index, item in enumerate(questions):
            if not isinstance(item, dict):
                continue
            slug = str(item.get("id") or "").strip()
            if not slug:
                continue
            payload = _payload_from_question(item)
            bind.execute(
                insert_question,
                {
                    "grammar_catalog_id": catalog_id,
                    "slug": slug[:128],
                    "sort_order": index,
                    "chapter": int(item.get("chapter") or 0),
                    "type": str(item.get("type") or "mcq")[:16],
                    "prompt": str(item.get("prompt") or ""),
                    "explain": str(item.get("explain") or ""),
                    "payload": json.dumps(payload),
                },
            )

    op.drop_column("grammar_catalog", "quiz")


def downgrade() -> None:
    bind = op.get_bind()
    json_type = _json_type(bind)
    op.add_column("grammar_catalog", sa.Column("quiz", json_type, nullable=True))

    catalogs = bind.execute(
        sa.text("SELECT id, quiz_weight FROM grammar_catalog WHERE quiz_weight IS NOT NULL")
    )
    questions_by_catalog: dict[int, list[dict[str, Any]]] = {}
    q_rows = bind.execute(
        sa.text(
            """
            SELECT grammar_catalog_id, slug, chapter, type, prompt, explain, payload, sort_order
            FROM grammar_question
            ORDER BY grammar_catalog_id, sort_order, id
            """
        )
    )
    for catalog_id, slug, chapter, qtype, prompt, explain, payload, _sort in q_rows:
        item = {
            "id": slug,
            "chapter": chapter,
            "type": qtype,
            "prompt": prompt,
            "explain": explain,
        }
        payload_dict = _as_dict(payload) or {}
        item.update(payload_dict)
        questions_by_catalog.setdefault(int(catalog_id), []).append(item)

    quiz_sql = "CAST(:quiz AS jsonb)" if bind.dialect.name == "postgresql" else ":quiz"
    update_quiz = sa.text(f"UPDATE grammar_catalog SET quiz = {quiz_sql} WHERE id = :id")
    for catalog_id, weight in catalogs:
        blob = json.dumps(
            {
                "version": 1,
                "weight": weight,
                "questions": questions_by_catalog.get(int(catalog_id), []),
            }
        )
        bind.execute(update_quiz, {"quiz": blob, "id": catalog_id})

    op.drop_index(
        op.f("ix_user_grammar_question_answered_at"),
        table_name="user_grammar_question",
    )
    op.drop_index(
        op.f("ix_user_grammar_question_grammar_question_id"),
        table_name="user_grammar_question",
    )
    op.drop_index(
        op.f("ix_user_grammar_question_user_id"),
        table_name="user_grammar_question",
    )
    op.drop_table("user_grammar_question")
    op.drop_index(
        op.f("ix_grammar_question_grammar_catalog_id"),
        table_name="grammar_question",
    )
    op.drop_table("grammar_question")
    op.drop_column("grammar_catalog", "quiz_weight")
