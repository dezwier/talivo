"""A pair's grammar catalog on the Guides tab (guide_catalog): which text model wrote it, which
pairs lack one, and the "Generate catalogs" button."""
from __future__ import annotations

from unittest.mock import patch

import pytest
from factories import admin_headers, ensure_lang, make_user
from fastapi.testclient import TestClient
from lfd_jobs.queue import run_job
from sqlmodel import Session, select

from app.core.database import engine
from app.core.jobs import admin_jobs
from app.models.grammar_catalog import GrammarCatalog
from app.services.grammar_catalog_service.catalog_upsert import upsert_catalog_for_pair
from app.services.grammar_catalog_service.guide_catalog import (
    catalog_models,
    catalog_queue,
    catalog_state,
)
from app.services.grammar_catalog_service.pair import GrammarPair
from app.worker import run_admin_prefill

NEW = "gpt-new"


@pytest.fixture(autouse=True)
def text_model(monkeypatch):
    for where in (
        "app.services.grammar_catalog_service.guide_catalog.current_model",
        "app.services.grammar_catalog_service.guide_queue.current_model",
        "app.services.ai_model_service.current_model",
        "app.api.v1.endpoints.admin.current_model",
        "app.crons.jobs.grammar_catalog.current_model",
    ):
        monkeypatch.setattr(where, lambda kind: NEW)


def _seed(session: Session) -> None:
    """Pairs qk-qa (catalog by NEW), qk-qb (catalog before the model was recorded), and qk-qc and
    qk-qd (no catalog; qk-qd has more users)."""
    for code in ("qk", "qa", "qb", "qc", "qd"):
        ensure_lang(session, code, f"Test {code.upper()}")
    entries = [(1, "g.one", "d", "e", "A1")]
    upsert_catalog_for_pair(session, GrammarPair("qk", "qa"), entries, llm_model=NEW)
    upsert_catalog_for_pair(session, GrammarPair("qk", "qb"), entries)
    for learning in ("qa", "qb", "qc", "qd", "qd"):
        make_user(session, lang_native="qk", lang_learning=learning)
    session.commit()


def test_states_and_missing_pairs(client: TestClient):
    client.get("/health")
    with Session(engine) as session:
        _seed(session)
        models = catalog_models(session)
        assert (models["qk-qa"], models["qk-qb"]) == (NEW, None)
        assert [catalog_state(s, models) for s in ("qk-qa", "qk-qb", "qk-qc")] == ["current", "older", "missing"]
        assert catalog_queue(session, natives=["qk"]) == ["qk-qd", "qk-qc"]
        assert catalog_queue(session, natives=["qk"], learnings=["qc"]) == ["qk-qc"]
        # The admin's queue: missing ones, then those of an older model.
        assert catalog_queue(session, natives=["qk"], older=True) == ["qk-qd", "qk-qc", "qk-qb"]


def test_the_overview_has_each_pairs_catalog(client: TestClient):
    with Session(engine) as session:
        _seed(session)
    r = client.get("/api/v1/admin/analytics/grammar-pair-overview?native_language=qk", headers=admin_headers())
    assert r.status_code == 200, r.text
    rows = {row["pair_key"]: row for row in r.json()["rows"]}
    assert (rows["qk-qa"]["catalog_state"], rows["qk-qa"]["catalog_model"]) == ("current", NEW)
    assert (rows["qk-qa"]["catalog_to_make"], rows["qk-qb"]["catalog_state"]) == (0, "older")
    assert rows["qk-qb"]["catalog_to_make"] == 1  # an older model's: the admin can remake it
    assert (rows["qk-qc"]["catalog_state"], rows["qk-qc"]["catalog_to_make"]) == ("missing", 1)


def test_a_catalog_run_makes_the_missing_pairs(client: TestClient):
    with Session(engine) as session:
        _seed(session)
    headers = admin_headers()
    r = client.post(
        "/api/v1/admin/cron-runs",
        json={"job_type": "grammar_catalog", "max_items": 1, "filters": {"natives": ["qk"]}},
        headers=headers,
    )
    assert r.status_code == 200, r.text
    assert (r.json()["candidate_count"], r.json()["total"]) == (3, 1)
    with patch("app.crons.jobs.grammar_catalog.run_items_job", return_value=0) as job:
        run_job(admin_jobs, run_admin_prefill, admin_jobs.claim(["admin"]))
    assert job.call_args.args[0] == ["qk-qd"]


def test_an_admin_run_remakes_an_older_models_catalog_as_a_new_generation(client: TestClient, monkeypatch):
    """The older catalog stays (its learners keep it); the new one, by NEW, is the latest."""
    from app.crons.jobs import grammar_catalog as job

    with Session(engine) as session:
        _seed(session)
    feature = {"name": "g.new", "description": "d", "example": "e", "cefr": "A1"}
    monkeypatch.setattr(job, "call_llm_json", lambda **_: ({"features": [feature]}, {"model_name": NEW}))
    monkeypatch.setattr(job, "_DEFAULT_COUNT", 1)
    monkeypatch.setattr(job, "write_catalog_yaml", lambda *a, **k: None)
    assert job.run_items_job(["qk-qa", "qk-qb"]) == 0  # qk-qa is current already: skipped
    with Session(engine) as session:
        models = catalog_models(session)
        assert (models["qk-qa"], models["qk-qb"]) == (NEW, NEW)
        labels = {
            row.model
            for row in session.exec(select(GrammarCatalog).where(GrammarCatalog.learning_language_code == "qb")).all()
        }
    assert labels == {"gemini-2.5-pro", NEW}
