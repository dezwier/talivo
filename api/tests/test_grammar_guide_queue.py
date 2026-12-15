"""What the grammar lesson and quiz generators make, in which order (guide_queue): the nightly
crons, the Guides tab's states and its generate buttons."""
from __future__ import annotations

from unittest.mock import patch

import pytest
from factories import admin_headers, ensure_lang, make_user
from fastapi.testclient import TestClient
from lfd_jobs.queue import run_job
from sqlmodel import Session

from app.core.database import engine
from app.core.jobs import admin_jobs
from app.crons.jobs import grammar_articles
from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.services.grammar_catalog_service.article_versions import store_article
from app.services.grammar_catalog_service.guide_queue import (
    candidate_ids,
    combo_coverage,
    is_candidate,
    lesson_state,
    order_candidates,
    quiz_state,
)
from app.services.grammar_catalog_service.pair import ComboBusyness
from app.worker import run_admin_prefill

NEW, MID, OLD = "gpt-new", "gpt-mid", "gpt-old"


@pytest.fixture(autouse=True)
def text_models(monkeypatch):
    for where in (
        "app.services.grammar_catalog_service.guide_queue.current_model",
        "app.services.grammar_catalog_service.article_versions.current_model",
        "app.services.ai_model_service.current_model",
        "app.api.v1.endpoints.admin.current_model",
    ):
        monkeypatch.setattr(where, lambda kind: NEW)
    for where in (
        "app.services.grammar_catalog_service.guide_queue.admin_models",
        "app.services.grammar_catalog_service.article_versions.admin_models",
    ):
        monkeypatch.setattr(where, lambda kind: [NEW, MID, OLD])


def _row(fid: int, learning: str, cefr: str, versions: dict, step: int = 1) -> dict:
    return {
        "id": fid, "name": f"f{fid}", "native_language_code": "en", "learning_language_code": learning,
        "cefr": cefr, "step": step, "versions": versions,
    }


def test_states_and_candidates():
    assert (lesson_state({}), quiz_state({})) == ("missing", "missing")
    assert (lesson_state({OLD: True}), quiz_state({OLD: True})) == ("older", "older")
    assert (lesson_state({NEW: False, OLD: True}), quiz_state({NEW: False, OLD: True})) == ("current", "older")
    assert (lesson_state({NEW: True}), quiz_state({NEW: True})) == ("current", "current")
    assert [is_candidate("lesson", v) for v in ({}, {OLD: True}, {NEW: False})] == [True, True, False]
    # A quiz needs an article; it goes on the current model's article when there is one.
    assert [is_candidate("quiz", v) for v in ({}, {OLD: False}, {OLD: True}, {NEW: False, OLD: True})] == [
        False, True, False, True,
    ]
    assert is_candidate("lesson", {NEW: True}, overwrite=True) is True


def test_order_a1_first_then_missing_then_oldest_model_then_users_and_pairs_take_turns():
    busyness = {
        ("en-aa", "A1"): ComboBusyness(users=1, reads=0),
        ("en-bb", "A1"): ComboBusyness(users=1, reads=0),
        ("en-cc", "A1"): ComboBusyness(users=5, reads=0),
        ("en-cc", "A2"): ComboBusyness(users=9, reads=50),
    }
    rows = [
        _row(1, "cc", "A2", {}),  # most users, but A2
        _row(2, "cc", "A1", {MID: False}),  # older: MID
        _row(3, "cc", "A1", {OLD: False}),  # older: OLD, the oldest goes first
        _row(4, "aa", "A1", {}, step=2),
        _row(5, "aa", "A1", {}, step=1),
        _row(6, "bb", "A1", {}, step=1),
        _row(7, "bb", "A1", {}, step=2),
        _row(8, "cc", "A1", {}, step=1),  # missing, more users than aa and bb
    ]
    ordered = [r["id"] for r in order_candidates("lesson", rows, busyness)]
    # A1 missing: cc (5 users), then aa and bb (1 user each) take turns, by step; then the
    # older ones, oldest model first; then A2.
    assert ordered == [8, 5, 6, 4, 7, 3, 2, 1]


def test_combo_coverage_counts_states_and_what_the_buttons_make():
    busyness = {("en-aa", "A1"): ComboBusyness(users=1, reads=0), ("en-aa", "A2"): ComboBusyness(0, 0)}
    rows = [
        _row(1, "aa", "A1", {}),
        _row(2, "aa", "A1", {OLD: True}),
        _row(3, "aa", "A1", {NEW: False}),
        _row(4, "aa", "A2", {}),
    ]
    cov = combo_coverage(rows, busyness)
    a1 = cov[("en-aa", "A1")]
    assert a1.lessons == {"current": 1, "older": 1, "missing": 1}
    assert a1.quizzes == {"current": 0, "older": 1, "missing": 2}
    assert (a1.lessons_to_make, a1.quizzes_to_make) == (2, 1)
    a2 = cov[("en-aa", "A2")]  # no users, no reads: nothing made there
    assert (a2.lessons["missing"], a2.lessons_to_make) == (1, 0)
    assert combo_coverage(rows, busyness, can_make=False)[("en-aa", "A1")].lessons_to_make == 0


def _seed(session: Session) -> tuple[int, int, int]:
    """A pair qg-qh with a learner: an A1 lesson without article, an A1 lesson by OLD with its
    quiz, and an A2 lesson without article."""
    ensure_lang(session, "qg", "Test QG")
    ensure_lang(session, "qh", "Test QH")
    rows = [
        GrammarCatalog(native_language_code="qg", learning_language_code="qh", name=n, description="d",
                       example="e", cefr=c, step=s)
        for n, c, s in (("g.a1.one", "A1", 1), ("g.a1.two", "A1", 2), ("g.a2", "A2", 1))
    ]
    session.add_all(rows)
    session.flush()
    store_article(session, rows[1], OLD, title="T", description="D", text="## One\n\nBody.")
    version = session.get(GrammarArticle, (int(rows[1].id), OLD))
    version.quiz_weight = "standard"
    session.add(version)
    make_user(session, lang_native="qg", lang_learning="qh")
    session.commit()
    return int(rows[0].id), int(rows[1].id), int(rows[2].id)


def test_candidate_ids_follow_the_filters(client: TestClient):
    client.get("/health")
    with Session(engine) as session:
        missing, older, _a2 = _seed(session)
        assert candidate_ids(session, "lesson", natives=["qg"], learnings=["qh"]) == [missing, older]
        assert candidate_ids(session, "lesson", natives=["qg"], learnings=["qh"], cefr=["A2"]) == []
        assert candidate_ids(session, "quiz", natives=["qg"], learnings=["qh"]) == []


def test_the_guides_overview_has_states_and_counts_per_row(client: TestClient):
    with Session(engine) as session:
        _seed(session)
    headers = admin_headers()
    r = client.get(
        "/api/v1/admin/analytics/grammar-pair-overview?native_language=qg&learning_language=qh",
        headers=headers,
    )
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["text_model"] == NEW
    rows = {row["cefr"]: row for row in body["rows"]}
    assert [row["cefr"] for row in body["rows"]] == ["A1", "A2"]
    assert rows["A1"]["lessons"] == {"current": 0, "older": 1, "missing": 1}
    assert rows["A1"]["quizzes"] == {"current": 0, "older": 1, "missing": 1}
    assert (rows["A1"]["lessons_to_make"], rows["A1"]["quizzes_to_make"]) == (2, 0)
    assert rows["A2"]["lessons_to_make"] == 0  # its learner is still at A1


def test_a_guides_run_makes_the_listed_lessons(client: TestClient, monkeypatch):
    with Session(engine) as session:
        missing, older, _a2 = _seed(session)
    headers = admin_headers()
    monkeypatch.setattr(
        grammar_articles,
        "call_llm_json",
        lambda **_kw: (
            {"description": "D", "text": "## New\n\nNew body.", "feature_title": "New"},
            {"total_tokens": 1, "cost_usd": 0.0, "model_name": NEW},
        ),
    )
    r = client.post(
        "/api/v1/admin/cron-runs",
        json={"job_type": "grammar_articles", "max_items": 1,
              "filters": {"natives": ["qg"], "languages": ["qh"], "cefr": ["A1"]}},
        headers=headers,
    )
    assert r.status_code == 200, r.text
    run = r.json()
    assert (run["candidate_count"], run["total"]) == (2, 1)
    job = admin_jobs.claim(["admin"])
    assert job is not None
    run_job(admin_jobs, run_admin_prefill, job)
    done = client.get(f"/api/v1/admin/cron-runs/{run['id']}", headers=headers).json()
    assert (done["status"], done["done"], done["failed"]) == ("completed", 1, 0)
    with Session(engine) as session:
        assert session.get(GrammarArticle, (missing, NEW)) is not None
        assert session.get(GrammarArticle, (older, NEW)) is None  # beyond the max


def test_a_guides_quiz_run_calls_the_quiz_job(client: TestClient):
    with Session(engine) as session:
        _missing, older, _a2 = _seed(session)
        store_article(session, session.get(GrammarCatalog, older), NEW, title="T", description="D", text="Body")
        session.commit()
    headers = admin_headers()
    r = client.post(
        "/api/v1/admin/cron-runs",
        json={"job_type": "grammar_article_quiz", "max_items": 5, "filters": {"natives": ["qg"], "languages": ["qh"]}},
        headers=headers,
    )
    assert r.status_code == 200, r.text
    with patch("app.crons.jobs.grammar_article_quiz.run_items_job", return_value=0) as job:
        run_job(admin_jobs, run_admin_prefill, admin_jobs.claim(["admin"]))
    assert job.call_args.args[0] == [older]
