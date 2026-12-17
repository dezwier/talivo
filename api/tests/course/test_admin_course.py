"""The admin's Course overview and the two admin run types."""
from unittest.mock import patch

from factories import ensure_lang, make_user
from fastapi.testclient import TestClient
from lfd_jobs.queue import run_job
from sqlmodel import Session

from app.core.database import engine
from app.core.jobs import admin_jobs
from app.models.models import TheoryCard
from app.models.user_course import UserCourse
from app.worker import run_admin_prefill

OVERVIEW = "/api/v1/admin/course/overview"
RUNS = "/api/v1/admin/cron-runs"
QUEUE_MODEL = "app.services.course_service.queue.current_model"


def _card(session, step, cefr, *, learning="it", generation=1, model=None, catalog="cat-m") -> int:
    card = TheoryCard(
        native_language_code="en", learning_language_code=learning, generation=generation, step=step,
        name=f"syntax.{learning}.g{generation}s{step}", cefr=cefr, scope="s", example="e",
        catalog_llm_model=catalog, content={"title": "t"} if model else None, card_llm_model=model,
    )
    session.add(card)
    session.commit()
    return card.id


def _world(session) -> list[int]:
    ensure_lang(session, "en", "English")
    ensure_lang(session, "it", "Italian")
    ensure_lang(session, "fr", "French")
    make_user(session, lang_native="en", lang_learning="it")
    make_user(session, lang_native="en", lang_learning="fr")  # a pair without a generation
    _card(session, 1, "A1", generation=1)  # an older generation
    return [
        _card(session, 1, "A1", generation=2, model="now"),
        _card(session, 2, "A1", generation=2, model="old"),
        _card(session, 3, "A1", generation=2),
        _card(session, 4, "A2", generation=2),
    ]


def test_admin_overview(client: TestClient, admin_user, auth_headers, monkeypatch):
    monkeypatch.setattr("app.api.v1.endpoints.admin_course.current_model", lambda kind: "now")
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "now")
    with Session(engine) as session:
        _world(session)
    assert client.get(OVERVIEW, headers=auth_headers).status_code == 403
    body = client.get(OVERVIEW, headers=admin_user[1]).json()
    assert body["text_model"] == "now"
    rows = {(r["stem"], r["cefr"]): r for r in body["rows"]}
    a1 = rows["en-it", "A1"]
    assert (a1["generation"], a1["total"], a1["current"], a1["older"], a1["missing"], a1["users"]) == (2, 3, 1, 1, 1, 1)
    assert "images" not in a1
    assert a1["catalog_llm_model"] == "cat-m"
    a2 = rows["en-it", "A2"]
    assert (a2["total"], a2["missing"]) == (1, 1)
    empty = rows["en-fr", ""]
    assert (empty["total"], empty["users"], empty["generation"]) == (0, 1, 0)
    assert len(body["rows"]) == 3


def test_admin_run_types(client: TestClient, admin_user, monkeypatch):
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "now")
    with Session(engine) as session:
        ids = _world(session)
    headers = admin_user[1]
    run = client.post(RUNS, json={"job_type": "theory_cards", "max_items": 10}, headers=headers)
    assert run.status_code == 200, run.text
    body = run.json()
    assert body["job_type"] == "theory_cards" and body["candidate_count"] == 3 and body["total"] == 3
    assert admin_jobs.get(body["id"]).payload["items"] == [[ids[2]], [ids[3]], [ids[1]]]
    admin_jobs.cancel(body["id"], force=True)

    run = client.post(
        RUNS, json={"job_type": "course_catalog", "max_items": 5, "filters": {"natives": ["en"]}}, headers=headers
    )
    assert run.status_code == 200, run.text
    body = run.json()
    assert body["job_type"] == "course_catalog"
    assert admin_jobs.get(body["id"]).payload["items"] == [["en-it"], ["en-fr"]] or \
        sorted(admin_jobs.get(body["id"]).payload["items"]) == [["en-fr"], ["en-it"]]


def test_admin_remake_run_lists_a_pair_levels_cards_also_current_ones(client: TestClient, admin_user, monkeypatch):
    """Remake (overwrite) for one pair and level: missing, older, then current cards; the worker
    hands overwrite to the theory_cards job."""
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "now")
    with Session(engine) as session:
        ids = _world(session)
    filters = {"natives": ["en"], "languages": ["it"], "cefr": ["A1"]}
    run = client.post(
        RUNS, json={"job_type": "theory_cards", "max_items": 3, "filters": filters, "overwrite": True},
        headers=admin_user[1],
    )
    assert run.status_code == 200, run.text
    body = run.json()
    assert (body["candidate_count"], body["total"], body["overwrite"]) == (3, 3, True)
    job = admin_jobs.get(body["id"])
    assert job.payload["items"] == [[ids[2]], [ids[1]], [ids[0]]] and job.payload["overwrite"] is True

    seen = {}
    with patch(
        "app.crons.jobs.theory_cards.run_items_job", side_effect=lambda items, **kw: seen.update(kw, items=items) or 0
    ):
        run_job(admin_jobs, run_admin_prefill, admin_jobs.claim(["admin"]))
    assert seen["items"] == [ids[2], ids[1], ids[0]] and seen["overwrite"] is True


def test_a_plain_card_run_does_not_overwrite(client: TestClient, admin_user, monkeypatch):
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "now")
    with Session(engine) as session:
        _world(session)
    run = client.post(RUNS, json={"job_type": "theory_cards", "max_items": 10}, headers=admin_user[1])
    assert run.status_code == 200 and run.json()["overwrite"] is False
    seen = {}
    with patch(
        "app.crons.jobs.theory_cards.run_items_job", side_effect=lambda items, **kw: seen.update(kw) or 0
    ):
        run_job(admin_jobs, run_admin_prefill, admin_jobs.claim(["admin"]))
    assert "overwrite" not in seen


def test_overwrite_is_only_for_card_runs(client: TestClient, admin_user, monkeypatch):
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "now")
    with Session(engine) as session:
        _world(session)
    for job_type in ("course_catalog", "lemma_prefill"):
        run = client.post(RUNS, json={"job_type": job_type, "max_items": 5, "overwrite": True}, headers=admin_user[1])
        assert run.status_code == 400 and "overwrite" in run.json()["detail"], (job_type, run.text)
    # Theory cards have no images: the job is gone.
    gone = client.post(RUNS, json={"job_type": "theory_images", "max_items": 5}, headers=admin_user[1])
    assert gone.status_code == 422


def test_a_remake_run_is_the_latest_generation_only(client: TestClient, admin_user, monkeypatch):
    """A user pinned to an older generation: a plain card run still lists its cards, a Remake
    (overwrite) only the latest generation's, every one of them (what the row shows)."""
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "now")
    with Session(engine) as session:
        ids = _world(session)
        pinned = make_user(session, lang_native="en", lang_learning="it")
        session.add(UserCourse(user_id=pinned.id, native_language_code="en", learning_language_code="it", generation=1))
        session.commit()
        old_card = session.exec(
            TheoryCard.__table__.select().where(TheoryCard.generation == 1)
        ).first().id
    filters = {"natives": ["en"], "languages": ["it"], "cefr": ["A1"]}
    plain = client.post(RUNS, json={"job_type": "theory_cards", "max_items": 10, "filters": filters},
                        headers=admin_user[1]).json()
    assert [old_card] in admin_jobs.get(plain["id"]).payload["items"]
    admin_jobs.cancel(plain["id"], force=True)

    remake = client.post(
        RUNS, json={"job_type": "theory_cards", "max_items": 3, "filters": filters, "overwrite": True},
        headers=admin_user[1],
    )
    assert remake.status_code == 200, remake.text
    body = remake.json()
    assert (body["candidate_count"], body["total"]) == (3, 3)
    assert admin_jobs.get(body["id"]).payload["items"] == [[ids[2]], [ids[1]], [ids[0]]]
