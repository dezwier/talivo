"""Admin prefill runs (the Cards tab's generate buttons): one admin_prefill job each on the
lfd_jobs "admin" queue, on the candidates under the tab's filters when it started."""
import threading
import time
from unittest.mock import patch

import pytest
from factories import ensure_lang, make_user
from fastapi.testclient import TestClient
from lfd_jobs.queue import run_job
from sqlmodel import Session

from app.core.database import engine
from app.core.jobs import admin_jobs, admin_worker_stopping
from app.models.models import Concept, ConceptImage, Lemma
from app.services.ai_model_service import LEGACY_MODEL, current_model
from app.worker import run_admin_prefill

RUNS = "/api/v1/admin/cron-runs"


def _work() -> None:
    """What `python -m app.worker --queue admin` does for one job."""
    job = admin_jobs.claim(["admin"])
    assert job is not None
    run_job(admin_jobs, run_admin_prefill, job)


def _concept(user_id: int, term: str) -> int:
    with Session(engine) as session:
        ensure_lang(session, "nl")
        concept = Concept(user_id=user_id, term=term)
        session.add(concept)
        session.commit()
        return concept.id


def _lemma(concept_id: int, language: str = "nl") -> int:
    with Session(engine) as session:
        lemma = Lemma(concept_id=concept_id, language_code=language)
        session.add(lemma)
        session.commit()
        return lemma.id


def _start(client: TestClient, headers: dict, **body) -> dict:
    body = {"max_items": 3, **body}
    body["filters"] = {"languages": ["nl"], "natives": ["en"], **body.get("filters", {})}
    response = client.post(RUNS, json=body, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


@pytest.fixture(autouse=True)
def _one_card(admin_user):
    """Something for every button to make: a concept without image, nl lemma or breakdown, and a
    user learning Dutch (only languages and pairs some user has are made)."""
    admin, _ = admin_user
    concept_id = _concept(admin.id, "Cron test card")
    with Session(engine) as session:
        ensure_lang(session, "en")
        make_user(session, lang_native="en", lang_learning="nl")
    return concept_id


def test_admin_cron_runs_require_admin(client: TestClient, auth_headers: dict):
    response = client.post(RUNS, json={"job_type": "vocab_lemma", "max_items": 5}, headers=auth_headers)
    assert response.status_code == 403


def test_a_run_is_queued_then_run_by_the_admin_worker(client: TestClient, admin_user, _one_card):
    admin, headers = admin_user
    run = _start(client, headers, job_type="vocab_lemma")
    assert run["status"] == "pending" and run["candidate_count"] == 1 and run["total"] == 1
    assert run["done"] == 0 and run["failed"] == 0
    assert run["admin_user_id"] == admin.id and run["cancel_requested"] is False
    job = admin_jobs.get(run["id"])
    assert job.queue == "admin" and job.kind == "admin_prefill"
    assert job.payload["items"] == [[_one_card, "nl"]]
    assert client.get(f"{RUNS}/{run['id']}/logs", params={"cursor": 0}, headers=headers).json() == {
        "lines": [], "cursor": 0, "status": "pending", "done": False,
    }

    def _fake_run(**kwargs):
        assert kwargs["items"] == [(_one_card, "nl")] and kwargs["max_items"] == 1
        kwargs["log_line"]("fake prefill started")
        print("printed line")
        kwargs["on_item"](True)
        return 0

    with patch("app.crons.jobs.vocab_lemma.run_prefill_job", side_effect=_fake_run):
        _work()
    done = client.get(f"{RUNS}/{run['id']}", headers=headers).json()
    assert done["status"] == "completed" and done["exit_code"] == 0 and done["finished_at"]
    assert (done["done"], done["failed"], done["total"]) == (1, 0, 1)
    logs = client.get(f"{RUNS}/{run['id']}/logs", params={"cursor": 0}, headers=headers).json()
    assert logs["lines"] == ["fake prefill started", "printed line"] and logs["done"] is True
    again = client.get(f"{RUNS}/{run['id']}/logs", params={"cursor": logs["cursor"]}, headers=headers).json()
    assert again["lines"] == []
    items = client.get(RUNS, headers=headers).json()["items"]
    assert [item["id"] for item in items] == [run["id"]]


def test_a_failing_run_is_failed_with_its_error_in_the_log(client: TestClient, admin_headers: dict):
    run = _start(client, admin_headers, job_type="vocab_image")
    with patch("app.crons.jobs.vocab_image.run_prefill_job", side_effect=RuntimeError("boom")):
        _work()
    failed = client.get(f"{RUNS}/{run['id']}", headers=admin_headers).json()
    assert failed["status"] == "failed" and failed["exit_code"] == 1
    lines = client.get(f"{RUNS}/{run['id']}/logs", headers=admin_headers).json()["lines"]
    assert lines == ["ERROR: RuntimeError: boom"]


def test_one_active_run_per_job_type(client: TestClient, admin_headers: dict):
    first = _start(client, admin_headers, job_type="vocab_image")
    second = client.post(RUNS, json={"job_type": "vocab_image", "max_items": 1}, headers=admin_headers)
    assert second.status_code == 409 and f"run_id={first['id']}" in second.json()["detail"]
    _start(client, admin_headers, job_type="vocab_lemma")  # another job type may run


def test_image_candidates_lack_the_current_models_image(client: TestClient, admin_user, _one_card):
    admin, headers = admin_user
    older_id = _concept(admin.id, "Has an older model's image")
    current_id = _concept(admin.id, "Has the current model's image")
    with Session(engine) as session:
        session.add(ConceptImage(concept_id=older_id, model=LEGACY_MODEL, asset_path="/assets/x.webp", mtime=1))
        session.add(ConceptImage(
            concept_id=current_id, model=current_model("image"), asset_path="/assets/y.webp", mtime=1,
        ))
        session.commit()
    run = _start(client, headers, job_type="vocab_image", max_items=1)
    assert (run["candidate_count"], run["total"]) == (2, 1)
    assert admin_jobs.get(run["id"]).payload["items"] == [[_one_card, "Cron test card"]]


def test_the_worker_makes_the_items_listed_when_the_run_started(client: TestClient, admin_user, _one_card):
    admin, headers = admin_user
    lemma_id = _lemma(_one_card)
    _lemma(_one_card, "en")  # a breakdown needs the card in both languages
    _start(client, headers, job_type="vocab_breakdown")
    _concept(admin.id, "Added after the start")
    seen = {}
    with patch(
        "app.crons.jobs.vocab_breakdown.job.run_prefill_job",
        side_effect=lambda **kw: seen.update(kw) or 0,
    ):
        _work()
    assert seen["items"] == [(lemma_id, "nl", "en")] and "rerun" not in seen


def test_nothing_to_make_is_400(client: TestClient, admin_headers: dict):
    response = client.post(
        RUNS, json={"job_type": "vocab_lemma", "filters": {"term": "no such card"}}, headers=admin_headers,
    )
    assert response.status_code == 400 and "Nothing to generate" in response.json()["detail"]


def test_cancel_a_queued_run(client: TestClient, admin_headers: dict):
    run = _start(client, admin_headers, job_type="vocab_lemma")
    cancelled = client.post(f"{RUNS}/{run['id']}/cancel", headers=admin_headers).json()
    assert cancelled["status"] == "cancelled" and cancelled["finished_at"]
    assert client.get(f"{RUNS}/{run['id']}/logs", headers=admin_headers).json()["lines"] == ["Cancelled while queued."]
    assert admin_jobs.claim(["admin"]) is None
    _start(client, admin_headers, job_type="vocab_lemma")  # no longer blocks a new run


def test_cancel_a_running_run_then_force_it(client: TestClient, admin_headers: dict):
    run = _start(client, admin_headers, job_type="vocab_lemma")
    status = lambda: client.get(f"{RUNS}/{run['id']}", headers=admin_headers).json()  # noqa: E731
    observed = threading.Event()

    def _fake_run(**kwargs):
        for _ in range(100):
            if kwargs["should_cancel"]():
                observed.set()
                return 0
            time.sleep(0.02)
        return 0

    with patch("app.crons.jobs.vocab_lemma.run_prefill_job", side_effect=_fake_run):
        worker = threading.Thread(target=_work)
        worker.start()
        deadline = time.time() + 5
        while status()["status"] != "running" and time.time() < deadline:
            time.sleep(0.02)
        asked = client.post(f"{RUNS}/{run['id']}/cancel", headers=admin_headers).json()
        assert asked["cancel_requested"] is True
        worker.join(timeout=10)
    assert observed.is_set() and status()["status"] == "cancelled"

    # A run whose worker is gone: the second cancel ends it.
    stuck = _start(client, admin_headers, job_type="vocab_lemma")
    admin_jobs.claim(["admin"])
    assert client.post(f"{RUNS}/{stuck['id']}/cancel", headers=admin_headers).json()["status"] == "running"
    forced = client.post(f"{RUNS}/{stuck['id']}/cancel", headers=admin_headers).json()
    assert forced["status"] == "cancelled"
    assert client.get(f"{RUNS}/{stuck['id']}/logs", headers=admin_headers).json()["lines"] == [
        "Cancel requested; stopping as soon as the current step finishes.",
        "Force-cancelled from admin.",
    ]


def test_a_deploy_stops_a_run_between_items_and_fails_it(client: TestClient, admin_headers: dict):
    run = _start(client, admin_headers, job_type="vocab_lemma")

    def _fake_run(**kwargs):
        kwargs["on_item"](True)
        admin_worker_stopping.set()  # SIGTERM: Railway stops the container seconds later
        assert kwargs["should_cancel"]()
        return 0

    try:
        with patch("app.crons.jobs.vocab_lemma.run_prefill_job", side_effect=_fake_run):
            _work()
    finally:
        admin_worker_stopping.clear()
    stopped = client.get(f"{RUNS}/{run['id']}", headers=admin_headers).json()
    assert stopped["status"] == "failed" and stopped["done"] == 1
    assert admin_jobs.get(run["id"]).error_code == "DEPLOY_STOPPED"
    lines = client.get(f"{RUNS}/{run['id']}/logs", headers=admin_headers).json()["lines"]
    assert lines[-1] == "Stopped by a deploy: run it again."


def test_admin_runs_keep_a_short_lease_they_renew():
    """A run killed mid-item fails when its lease runs out: minutes, not a day."""
    assert admin_jobs.lease.total_seconds() <= 900


def test_a_run_waiting_for_slow_calls_keeps_its_lease(client: TestClient, admin_headers: dict, monkeypatch):
    from app.services.admin_cron_run_service import service

    monkeypatch.setattr(service, "ALIVE_EVERY_SECONDS", 0.0)
    _start(client, admin_headers, job_type="vocab_lemma")
    renewed = []
    real = admin_jobs.progress
    monkeypatch.setattr(admin_jobs, "progress", lambda *a, **kw: renewed.append(1) or real(*a, **kw))

    def _fake_run(**kwargs):
        assert not kwargs["should_cancel"]() and len(renewed) == 1  # no item done yet
        return 0

    with patch("app.crons.jobs.vocab_lemma.run_prefill_job", side_effect=_fake_run):
        _work()
    assert len(renewed) >= 2


def test_unknown_run_is_404(client: TestClient, admin_headers: dict):
    for path in ("", "/logs"):
        assert client.get(f"{RUNS}/nope{path}", headers=admin_headers).status_code == 404
    assert client.post(f"{RUNS}/nope/cancel", headers=admin_headers).status_code == 404


def test_a_run_that_cannot_be_queued_is_503(client: TestClient, admin_headers: dict, monkeypatch):
    def _down(*_a, **_k):
        raise RuntimeError("database down")

    monkeypatch.setattr(admin_jobs, "enqueue", _down)
    response = client.post(RUNS, json={"job_type": "vocab_lemma", "max_items": 5}, headers=admin_headers)
    assert response.status_code == 503


# The old names (an admin older than them) still start their job, and the run has the new name.
@pytest.mark.parametrize(
    "job_type,module",
    [
        ("vocab_lemma", "vocab_lemma"), ("vocab_image", "vocab_image"),
        ("vocab_breakdown", "vocab_breakdown.job"), ("lemma_prefill", "vocab_lemma"),
        ("image_prefill", "vocab_image"), ("lemma_breakdown_prefill", "vocab_breakdown.job"),
        ("grammar_breakdown_prefill", "vocab_breakdown.job"),
    ],
)
def test_every_job_type_runs(client: TestClient, admin_headers: dict, job_type: str, module: str, _one_card):
    if "breakdown" in job_type:
        _lemma(_one_card)
        _lemma(_one_card, "en")
    run = _start(client, admin_headers, job_type=job_type)
    assert run["job_type"] == module.removesuffix(".job")
    with patch(f"app.crons.jobs.{module}.run_prefill_job", return_value=0) as prefill:
        _work()
    prefill.assert_called_once()
    assert client.get(f"{RUNS}/{run['id']}", headers=admin_headers).json()["status"] == "completed"


def test_a_run_queued_under_an_old_name_runs_and_lists_under_the_new_one(client: TestClient, admin_user):
    admin, headers = admin_user
    run_id = admin_jobs.enqueue(
        "admin_prefill",
        {"job_type": "lemma_prefill", "max_items": 1, "candidate_count": 1, "admin_user_id": admin.id,
         "filters": {}, "items": [[1]]},
        queue="admin", subject="admin_prefill:lemma_prefill", dedupe_key="admin_prefill:lemma_prefill",
    )
    with patch("app.crons.jobs.vocab_lemma.run_prefill_job", return_value=0) as prefill:
        _work()
    prefill.assert_called_once()
    run = client.get(f"{RUNS}/{run_id}", headers=headers).json()
    assert run["job_type"] == "vocab_lemma" and run["status"] == "completed"


def test_runs_of_a_removed_job_type_fail_and_are_left_out(client: TestClient, admin_user):
    """An old Course run (grammar_articles) still queued when its job was removed: the admin worker
    fails it with a log line, and the run list and status leave it out instead of failing."""
    admin, headers = admin_user
    run_id = admin_jobs.enqueue(
        "admin_prefill",
        {"job_type": "grammar_articles", "max_items": 1, "candidate_count": 1, "admin_user_id": admin.id,
         "filters": {}, "items": [[1]]},
        queue="admin", subject="admin_prefill:grammar_articles", dedupe_key="admin_prefill:grammar_articles",
    )
    with patch("app.crons.jobs.vocab_breakdown.job.run_prefill_job") as breakdown:
        _work()
    breakdown.assert_not_called()
    job = admin_jobs.get(run_id)
    assert job.status == "failed"
    from app.services.admin_cron_run_service.service import job_log

    assert job_log.read(run_id, 0)[0] == ["ERROR: ValueError: job type 'grammar_articles' no longer exists"]
    listed = client.get(RUNS, headers=headers)
    assert listed.status_code == 200 and run_id not in [item["id"] for item in listed.json()["items"]]
    assert client.get(f"{RUNS}/{run_id}", headers=headers).status_code == 404
    assert client.post(f"{RUNS}/{run_id}/cancel", headers=headers).status_code == 404


def test_generation_model_is_frozen_on_queue_and_scoped_to_worker(client, admin_headers):
    default = current_model("text")
    run = _start(client, admin_headers, job_type="vocab_lemma", generation_model="gpt-6-luna")
    assert run["generation_model"] == "gpt-6-luna"
    assert admin_jobs.get(run["id"]).payload["generation_model"] == "gpt-6-luna"
    assert current_model("text") == default
    seen = []

    def record_model(**kwargs):
        seen.append(current_model("text"))
        return 0

    with patch("app.crons.jobs.vocab_lemma.run_prefill_job", side_effect=record_model):
        _work()
    assert seen == ["gpt-6-luna"]
    assert current_model("text") == default


def test_generation_options_and_invalid_combinations(client, admin_headers):
    options = client.get("/api/v1/admin/generation-models", headers=admin_headers).json()
    for name in ("theory_catalog", "theory_card", "vocab_breakdown", "vocab_lemma"):
        assert "gpt-6-luna" in options[name]["choices"]
    assert "gpt-6-luna" not in options["vocab_image"]["choices"]
    for job, model in [("vocab_image", "gpt-6-luna"), ("vocab_lemma", "unlisted")]:
        result = client.post(RUNS, json={"job_type": job, "generation_model": model}, headers=admin_headers)
        assert result.status_code == 400
    assert client.get("/api/v1/admin/cards/lemmas/stats", params={"generation_model": "gpt-6-luna"},
                      headers=admin_headers).json()["text_model"] == "gpt-6-luna"


def test_a_stale_prompt_run_makes_current_work_again(client, admin_headers, _one_card):
    from app.models.models import LemmaVersion

    lid = _lemma(_one_card)
    with Session(engine) as session:
        session.add(LemmaVersion(lemma_id=lid, model=current_model("text"), content="{}"))
        session.commit()
    with patch("app.crons.jobs.vocab_lemma.run_prefill_job", return_value=0) as run:
        _start(client, admin_headers, job_type="vocab_lemma", filters={"stale_prompts": True})
        _work()
        assert run.call_args.kwargs["rerun"] is True


def test_explicit_prompt_refresh_rechecks_the_queue(client, admin_headers, _one_card):
    from app.models.models import LemmaVersion

    lid = _lemma(_one_card)
    model = current_model("text")
    with Session(engine) as session:
        session.add(LemmaVersion(lemma_id=lid, model=model, content="{}"))
        session.commit()
    with patch("app.crons.jobs.vocab_lemma.run_prefill_job", return_value=0) as run:
        _start(client, admin_headers, job_type="vocab_lemma", filters={"prompt_status": "untracked"})
        _work()
        assert run.call_args.kwargs["rerun"] is True
        _start(client, admin_headers, job_type="vocab_lemma", filters={"prompt_status": "untracked"})
        with Session(engine) as session:
            session.get(LemmaVersion, (lid, model)).prompt_version = "tracked"
            session.commit()
        _work()
        assert run.call_count == 1


def test_a_run_lists_no_more_than_its_maximum_and_counts_the_rest(client: TestClient, admin_headers, _one_card):
    """Every lemma in every explanation language is far too much to list for a run of a few."""
    from app.services.admin_cards import candidates

    for code in ("nl", "en", "fr", "de"):
        with Session(engine) as session:
            ensure_lang(session, code)
        _lemma(_one_card, code)
    listed: list[int | None] = []
    real = candidates.breakdown_candidates

    def spy(session, f, limit=None, **kwargs):
        listed.append(limit)
        return real(session, f, limit, **kwargs)

    filters = {"languages": ["nl"], "natives": ["de", "en", "fr"]}
    with patch.object(candidates, "breakdown_candidates", spy):
        run = _start(client, admin_headers, job_type="vocab_breakdown", max_items=1, filters=filters)
    assert listed == [1] and run["total"] == 1 and run["candidate_count"] == 3
