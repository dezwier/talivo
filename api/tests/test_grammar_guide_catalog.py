"""A pair's grammar catalog on the Guides tab (guide_catalog): which text model wrote it, which
pairs lack one, and the "Generate catalogs" button."""
from __future__ import annotations

from unittest.mock import patch

import pytest
from factories import admin_headers, ensure_lang, make_user
from fastapi.testclient import TestClient
from lfd_jobs.queue import run_job
from sqlmodel import Session

from app.core.database import engine
from app.core.jobs import admin_jobs
from app.models.grammar_catalog import GrammarCatalog
from app.services.grammar_catalog_service.catalog_upsert import upsert_catalog_for_pair
from app.services.grammar_catalog_service.guide_catalog import (
    catalog_models,
    catalog_state,
    missing_catalog_pairs,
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
        assert missing_catalog_pairs(session, natives=["qk"]) == ["qk-qd", "qk-qc"]
        assert missing_catalog_pairs(session, natives=["qk"], learnings=["qc"]) == ["qk-qc"]


def test_the_overview_has_each_pairs_catalog(client: TestClient):
    with Session(engine) as session:
        _seed(session)
    r = client.get("/api/v1/admin/analytics/grammar-pair-overview?native_language=qk", headers=admin_headers())
    assert r.status_code == 200, r.text
    rows = {row["pair_key"]: row for row in r.json()["rows"]}
    assert (rows["qk-qa"]["catalog_state"], rows["qk-qa"]["catalog_model"]) == ("current", NEW)
    assert (rows["qk-qb"]["catalog_state"], rows["qk-qb"]["catalog_to_make"]) == ("older", 0)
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
    assert (r.json()["candidate_count"], r.json()["total"]) == (2, 1)
    with patch("app.crons.jobs.grammar_catalog.run_items_job", return_value=0) as job:
        run_job(admin_jobs, run_admin_prefill, admin_jobs.claim(["admin"]))
    assert job.call_args.args[0] == ["qk-qd"]
