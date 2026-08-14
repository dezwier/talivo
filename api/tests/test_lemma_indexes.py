"""Lemma lookup indexes used by dictionary and lesson generation."""
from sqlalchemy import inspect, text

from app.core.database import engine
from app.models.lemma import Lemma


def test_lemma_model_declares_concept_language_indexes():
    table = Lemma.__table__
    index_names = {index.name for index in table.indexes}
    assert "ix_lemma_concept_id_language_code" in index_names
    assert "ix_lemma_language_code" in index_names


def test_lemma_indexes_exist_on_test_database():
    inspector = inspect(engine)
    index_names = {index["name"] for index in inspector.get_indexes("lemma")}
    assert "ix_lemma_concept_id_language_code" in index_names
    assert "ix_lemma_language_code" in index_names


def test_lemma_concept_language_lookup_uses_index():
    dialect = engine.dialect.name
    sql = (
        "SELECT id FROM lemma WHERE concept_id = 1 AND language_code = 'en'"
    )
    with engine.connect() as conn:
        if dialect == "sqlite":
            rows = conn.execute(text(f"EXPLAIN QUERY PLAN {sql}")).fetchall()
            plan = " ".join(str(row[-1]) for row in rows).lower()
            assert "ix_lemma_concept_id_language_code" in plan
        elif dialect == "postgresql":
            rows = conn.execute(text(f"EXPLAIN {sql}")).fetchall()
            plan = " ".join(str(row[0]) for row in rows).lower()
            # Empty tables may seq-scan; the index must still be present.
            if "seq scan" not in plan:
                assert "ix_lemma_concept_id_language_code" in plan
        else:
            raise AssertionError(f"unexpected dialect {dialect}")
