"""Lemma lookup indexes used by dictionary and lesson generation."""
from factories import ensure_lang
from sqlalchemy import text
from sqlmodel import Session

from app.core.database import engine
from app.models.lemma import Lemma
from app.models.models import Concept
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
    """With many lemmas in one language, the lookup by concept and language takes the
    composite index (the planner chooses by the table's statistics, so the test makes them)."""
    with Session(engine) as session:
        ensure_lang(session, "en")
        concepts = [Concept(term=f"word {i}") for i in range(300)]
        session.add_all(concepts)
        session.flush()
        session.add_all(Lemma(concept_id=c.id, language_code="en") for c in concepts)
        session.commit()
    sql = "SELECT id FROM lemma WHERE concept_id = 1 AND language_code = 'en'"
    with engine.connect() as conn:
        if engine.dialect.name == "sqlite":
            conn.execute(text("ANALYZE"))
            rows = conn.execute(text(f"EXPLAIN QUERY PLAN {sql}")).fetchall()
            plan = " ".join(str(row[-1]) for row in rows).lower()
        else:
            conn.execute(text("ANALYZE lemma"))
            conn.execute(text("SET enable_seqscan = off"))
            plan = " ".join(str(row[0]) for row in conn.execute(text(f"EXPLAIN {sql}"))).lower()
    assert "ix_lemma_concept_id_language_code" in plan
