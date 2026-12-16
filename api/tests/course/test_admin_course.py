"""The admin's Course overview and the two admin run types."""
from factories import ensure_lang, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.core.jobs import admin_jobs
from app.models.models import TheoryCard

OVERVIEW = "/api/v1/admin/course/overview"
RUNS = "/api/v1/admin/cron-runs"
QUEUE_MODEL = "app.services.course_service.queue.current_model"


def _card(session, step, cefr, *, learning="it", generation=1, model=None, image=None, catalog="cat-m") -> int:
    card = TheoryCard(
        native_language_code="en", learning_language_code=learning, generation=generation, step=step,
        name=f"syntax.{learning}.g{generation}s{step}", cefr=cefr, scope="s", example="e",
        catalog_llm_model=catalog, content={"title": "t"} if model else None, card_llm_model=model,
        image_path=image,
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
        _card(session, 1, "A1", generation=2, model="now", image="/assets/x.webp"),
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
    assert (a1["generation"], a1["total"], a1["current"], a1["older"], a1["missing"], a1["images"], a1["users"]) == (
        2, 3, 1, 1, 1, 1, 1)
    assert a1["catalog_llm_model"] == "cat-m"
    a2 = rows["en-it", "A2"]
    assert (a2["total"], a2["missing"], a2["images"]) == (1, 1, 0)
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
