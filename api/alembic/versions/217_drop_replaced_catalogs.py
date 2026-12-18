"""Delete the theory catalogs a newer catalog by the same text model replaced (once).

From now on the theory_catalog job deletes them when it stores the new generation
(catalog_store.drop_replaced_generations); this does the same for the pairs made before: for each
pair, every generation older than its latest that the latest's model made too, with its questions,
learners' deck rows, the exercises on either, and the pins on it. Another model's stays.

Revision ID: 217_drop_replaced_catalogs
Revises: 216_content_job_times
"""

from collections import defaultdict

import sqlalchemy as sa

from alembic import op

revision = "217_drop_replaced_catalogs"
down_revision = "216_content_job_times"
branch_labels = None
depends_on = None

_CARDS = (
    "SELECT id FROM theory_card WHERE native_language_code = :n AND learning_language_code = :t"
    " AND generation IN :g"
)
_STATEMENTS = (
    "DELETE FROM exercise WHERE user_theory_card_id IN"
    f" (SELECT id FROM user_theory_card WHERE theory_card_id IN ({_CARDS}))"
    f" OR theory_question_id IN (SELECT id FROM theory_question WHERE theory_card_id IN ({_CARDS}))",
    f"DELETE FROM user_theory_card WHERE theory_card_id IN ({_CARDS})",
    f"DELETE FROM theory_question WHERE theory_card_id IN ({_CARDS})",
    "DELETE FROM user_course WHERE native_language_code = :n AND learning_language_code = :t"
    " AND generation IN :g",
    "DELETE FROM theory_card WHERE native_language_code = :n AND learning_language_code = :t"
    " AND generation IN :g",
)


def replaced(rows) -> dict[tuple[str, str], list[int]]:
    """(native, learning, generation, model) rows -> per pair the generations to delete."""
    by_pair: dict[tuple[str, str], list[tuple[int, str]]] = defaultdict(list)
    for native, learning, generation, model in rows:
        by_pair[(native, learning)].append((int(generation), model))
    out: dict[tuple[str, str], list[int]] = {}
    for pair, generations in by_pair.items():
        latest, model = max(generations)
        old = sorted(g for g, m in generations if g < latest and m == model)
        if old:
            out[pair] = old
    return out


def upgrade() -> None:
    bind = op.get_bind()
    rows = bind.execute(
        sa.text(
            "SELECT native_language_code, learning_language_code, generation, MIN(catalog_llm_model)"
            " FROM theory_card GROUP BY native_language_code, learning_language_code, generation"
        )
    ).all()
    for (native, learning), old in replaced(rows).items():
        for statement in _STATEMENTS:
            bind.execute(
                sa.text(statement).bindparams(sa.bindparam("g", expanding=True)),
                {"n": native, "t": learning, "g": old},
            )


def downgrade() -> None:
    pass  # the deleted catalogs are not made again
