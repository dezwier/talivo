"""The shared admin pages (lfd-admin): Users and Ops, through the admin gateway key."""

import pytest
from factories import ensure_lang, ensure_script, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.models.models import User

KEY = "gateway-test-key-lfd-0123456789"


@pytest.fixture
def gateway(client: TestClient, monkeypatch):
    admin = make_user(is_admin=True)
    monkeypatch.setattr(settings, "admin_gateway_key", KEY)
    monkeypatch.setattr(settings, "admin_gateway_user_email", admin.email)
    client.headers["X-Admin-Gateway-Key"] = KEY
    return admin


def test_only_the_gateway_gets_in(client: TestClient, auth_headers: dict, monkeypatch):
    monkeypatch.setattr(settings, "admin_gateway_key", KEY)
    assert client.get("/api/v1/admin/lfd/users", headers=auth_headers).status_code == 401
    assert client.get("/api/v1/admin/lfd/users", headers={"X-Admin-Gateway-Key": "wrong"}).status_code == 401


def test_users_with_talivos_columns(client: TestClient, gateway):
    with Session(engine) as session:
        for code, name in (("nl", "Dutch"), ("fr", "French")):
            ensure_lang(session, code).name = name
        session.commit()
    learner = make_user(lang_native="nl", lang_learning="fr", daily_goal=15)
    body = client.get("/api/v1/admin/lfd/users", params={"search": learner.email}).json()
    assert body["total"] == 1
    item = body["items"][0]
    assert item["id"] == learner.id and item["name"] == learner.username
    assert item["is_premium"] is False
    assert item["columns"]["Native"] == "Dutch" and item["columns"]["Learning"] == "French"
    assert item["columns"]["Daily goal"] == 15
    assert "Native" in body["columns"]
    # The table filters on native and learning language, by the languages' names.
    make_user(lang_native="fr", lang_learning="nl")
    assert [f["label"] for f in body["filters"]] == ["Native", "Learning"]
    assert {"value": "nl", "label": "Dutch", "count": 1} in body["filters"][0]["options"]
    picked = client.get("/api/v1/admin/lfd/users", params={"filter": ["Native=nl", "Learning=fr"]}).json()
    assert [u["id"] for u in picked["items"]] == [learner.id]


def test_users_over_time(client: TestClient, gateway):
    body = client.get("/api/v1/admin/lfd/users/over-time", params={"days": 30}).json()
    assert len(body["buckets"]) == 30 and sum(b["count"] for b in body["buckets"]) >= 1
    assert body["before"] >= 0


def test_make_admin_and_delete(client: TestClient, gateway):
    learner = make_user()
    assert client.patch(f"/api/v1/admin/lfd/users/{learner.id}", json={"is_admin": True}).json()["is_admin"] is True
    assert client.delete(f"/api/v1/admin/lfd/users/{learner.id}").status_code == 204
    with Session(engine) as session:
        assert session.get(User, learner.id) is None
    assert client.delete(f"/api/v1/admin/lfd/users/{gateway.id}").status_code == 400


def test_ops_shows_queue_scheduled_jobs_and_talivos_figures(client: TestClient, gateway):
    body = client.get("/api/v1/admin/lfd/ops").json()
    assert isinstance(body["queue"], dict)
    assert {"trophies"} <= {job["id"] for job in body["scheduled"]}
    labels = [f["label"] for f in body["figures"]]
    assert "Database connections" in labels


def test_ops_edits_scheduled_jobs_in_lfd_cron_settings(client: TestClient, gateway):
    from app.crons.config import cron_settings, load_cron_config

    body = client.get("/api/v1/admin/lfd/ops").json()
    assert body["editable"] is True
    trophies = next(j for j in body["scheduled"] if j["id"] == "trophies")
    assert trophies["custom"] is False and trophies["default"]["schedule"] == "15 0 * * *"

    r = client.put("/api/v1/admin/lfd/ops/scheduled/trophies", json={"enabled": False, "schedule": "30 1 * * *", "params": {}})
    assert r.status_code == 200
    assert cron_settings.overlay() == {"trophies": {"enabled": False, "schedule": "30 1 * * *", "params": {}}}
    assert next(j for j in load_cron_config().jobs if j.id == "trophies").enabled is False
    trophies = next(j for j in client.get("/api/v1/admin/lfd/ops").json()["scheduled"] if j["id"] == "trophies")
    assert (trophies["enabled"], trophies["schedule"], trophies["custom"]) == (False, "30 1 * * *", True)

    assert client.delete("/api/v1/admin/lfd/ops/scheduled/trophies").status_code == 204
    trophies = next(j for j in client.get("/api/v1/admin/lfd/ops").json()["scheduled"] if j["id"] == "trophies")
    assert trophies["custom"] is False and trophies["enabled"] is True


def test_ops_ignores_settings_and_runs_of_removed_jobs(client: TestClient, gateway):
    """The old Course's jobs left rows in lfd_cron_settings and lfd_job_runs: Ops still lists."""
    from datetime import datetime, timezone

    from lfd_jobs.runlog import SqlRunLog

    from app.crons.config import cron_settings

    cron_settings.put("grammar_articles", {"enabled": True, "schedule": "0 3 * * *", "params": {"max_pairs": 20}})
    log = SqlRunLog(engine)
    run = log.start("grammar_article_quiz", datetime.now(timezone.utc))
    log.finish(run, at=datetime.now(timezone.utc), exit_code=0, duration_s=1.0, summary=None)
    r = client.get("/api/v1/admin/lfd/ops")
    assert r.status_code == 200
    ids = {job["id"] for job in r.json()["scheduled"]}
    assert "theory_catalog" in ids and not ids & {"grammar_articles", "grammar_article_quiz"}


def test_analytics_events_reach_the_admin(client: TestClient, auth_headers: dict, gateway):
    from app.core.analytics import analytics

    key = client.headers.pop("X-Admin-Gateway-Key")  # the phone has no gateway key
    before = client.post("/api/v1/analytics/events", json={"events": [{"name": "app_open"}], "install_id": "abc"})
    assert before.json() == {"saved": 1}
    signed_in = client.post(
        "/api/v1/analytics/events", json={"events": [{"name": "app_open"}]}, headers=auth_headers
    )
    assert signed_in.json() == {"saved": 1}
    assert client.post("/api/v1/analytics/events", json={"events": [{"name": "Bad"}], "install_id": "abc"}).status_code == 422
    client.headers["X-Admin-Gateway-Key"] = key

    body = client.get("/api/v1/admin/lfd/analytics/active", params={"days": 30}).json()
    assert body["dau"] >= 2
    events = client.get("/api/v1/admin/lfd/analytics/events", params={"days": 7}).json()
    assert any(e["name"] == "app_open" for e in events["items"])
    assert analytics.forget("i:abc") == 1


def test_users_overview_counts_cards_learned_lessons_and_exercises(client: TestClient, gateway):
    from datetime import datetime, timedelta

    from factories import make_card

    from app.models.models import Exercise, Lesson

    learner = make_user()
    idle = make_user(created_at=datetime.utcnow() - timedelta(days=60))
    now = datetime.utcnow()
    with Session(engine) as session:
        ensure_script(session, "en", script_id=1)
        cards = [make_card(session, user_id=learner.id, term=f"word {n}") for n in range(3)]
        # Learned long ago: not in the last week.
        make_card(session, user_id=idle.id, term="old", created_time=now - timedelta(days=40))
        lesson = Lesson(user_id=learner.id, learning_language="en", kind="new", start_time=now, end_time=now)
        session.add(lesson)
        session.flush()
        for card in cards[:2]:
            session.add(Exercise(user_lemma_script_id=card.id, lesson_id=lesson.id, exercise_type="Discovery",
                                 result="success", start_time=now, end_time=now))
        session.commit()

    body = client.get("/api/v1/admin/lfd/users/overview", params={"period": "7"}).json()
    lines = {s["key"]: s for s in body["series"]}
    assert list(lines) == ["users", "active", "signed_in", "new", "Cards learned", "Lessons", "Exercises"]
    assert (lines["Cards learned"]["total"], lines["Lessons"]["total"], lines["Exercises"]["total"]) == (3, 1, 2)
    assert lines["Cards learned"]["data"][-1] == 3 and len(body["labels"]) == 7
    today = client.get("/api/v1/admin/lfd/users/overview", params={"period": "today"}).json()
    assert {s["key"]: s["total"] for s in today["series"]}["Exercises"] == 2

    people = client.get("/api/v1/admin/lfd/users/active", params={"period": "7", "sort": "Cards learned"}).json()
    assert people["labels"] == ["Cards learned", "Lessons", "Exercises"]
    first = people["items"][0]
    assert first["id"] == learner.id and first["activity"] == {"Cards learned": 3, "Lessons": 1, "Exercises": 2}
    assert idle.id not in [u["id"] for u in people["items"]]
    assert idle.id in [u["id"] for u in client.get(
        "/api/v1/admin/lfd/users/active", params={"period": "90", "limit": 200}).json()["items"]]
