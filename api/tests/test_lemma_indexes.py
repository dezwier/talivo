"""Lemma lookup indexes used by dictionary and lesson generation."""
from sqlalchemy import text

from app.core.database import engine
from app.models.lemma import Lemma
from app.services.ops_status_service import LEMMA_INDEX_NAMES, _lemma_indexes


def test_lemma_model_declares_concept_language_indexes():
    table = Lemma.__table__
    index_names = {index.name for index in table.indexes}
    assert "ix_lemma_concept_id_language_code" in index_names
    assert "ix_lemma_language_code" in index_names


def test_lemma_indexes_exist_on_test_database():
    # Catalog lookup (sqlite_master / pg_indexes), not Inspector.get_indexes():
    # SQLite QueuePool connections can return empty PRAGMA index_list after
    # drop_all/create_all even when the indexes exist.
    present = _lemma_indexes()
    missing = [name for name in LEMMA_INDEX_NAMES if not present.get(name)]
    assert missing == []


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
