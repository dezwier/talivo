"""user_grammar: reading start/stop, favorite, catalog flags."""
from __future__ import annotations

from datetime import datetime, timedelta

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    GrammarCatalog,
    Language,
    UserGrammar,
    UserGrammarReadEvent,
)
from app.services.grammar_catalog_service.quiz import replace_quiz_for_catalog


def _seed_grammar_article(session: Session) -> tuple[int, int]:
    """Returns (grammar_catalog_id, grammar_catalog_id) — article id is the catalog id."""
    if session.exec(select(Language).where(Language.code == "en")).first() is None:
        session.add(Language(code="en", name="English (British)"))
        session.flush()
    gc = GrammarCatalog(
        native_language_code="en",
        learning_language_code="en",
        name="g.test.feature",
        description="d",
        example="e",
        cefr="A1",
        step=1,
        title="T",
        article_description="D",
        text="body",
    )
    session.add(gc)
    session.commit()
    session.refresh(gc)
    cid = int(gc.id)
    return cid, cid


def test_reading_start_requires_auth(client: TestClient):
    """POST reading/start without token returns 401 or 403 (depends on HTTPBearer)."""
    r = client.post("/api/v1/grammar-catalog/articles/1/reading/start")
    assert r.status_code in (401, 403)


def test_reading_start_404(client: TestClient, auth_headers: dict):
    r = client.post(
        "/api/v1/grammar-catalog/articles/999999/reading/start",
        headers=auth_headers,
    )
    assert r.status_code == 404


def test_reading_start_stop_and_favorite(client: TestClient, test_user: tuple):
    _, headers = test_user
    with Session(engine) as session:
        _cid, aid = _seed_grammar_article(session)

    r = client.post(
        f"/api/v1/grammar-catalog/articles/{aid}/reading/start",
        headers=headers,
    )
    assert r.status_code == 200
    data = r.json()
    assert data["grammar_article_id"] == aid
    assert data["total_read_seconds"] == 0
    assert data["article_read"] is False

    r2 = client.post(
        f"/api/v1/grammar-catalog/articles/{aid}/reading/stop",
        headers=headers,
    )
    assert r2.status_code == 200
    assert r2.json()["total_read_seconds"] >= 0

    r3 = client.patch(
        f"/api/v1/grammar-catalog/articles/{aid}/favorite",
        headers=headers,
        json={"is_favorite": True},
    )
    assert r3.status_code == 200
    assert r3.json()["grammar_article_id"] == aid

    cat = client.get(
        "/api/v1/grammar-catalog",
        params={
            "learning_language_code": "en",
            "native_language_code": "en",
        },
        headers=headers,
    )
    assert cat.status_code == 200
    feats = cat.json()["features"]
    row = next(f for f in feats if f["id"] == _cid)
    assert row["article_favorite"] is True


def test_catalog_article_read_flag_when_finished(client: TestClient, test_user: tuple):
    user, headers = test_user
    with Session(engine) as session:
        cid, aid = _seed_grammar_article(session)
        ug = session.exec(
            select(UserGrammar).where(
                UserGrammar.user_id == user.id,
                UserGrammar.grammar_catalog_id == aid,
            )
        ).first()
        if ug is None:
            ug = UserGrammar(
                user_id=int(user.id),
                grammar_catalog_id=aid,
                is_favorite=False,
                is_read=True,
                total_read_seconds=0,
                session_started_at=None,
            )
            session.add(ug)
        else:
            ug.is_read = True
        session.commit()

    cat = client.get(
        "/api/v1/grammar-catalog",
        params={
            "learning_language_code": "en",
            "native_language_code": "en",
        },
        headers=headers,
    )
    assert cat.status_code == 200
    feats = cat.json()["features"]
    row = next(f for f in feats if f["id"] == cid)
    assert row["article_read"] is True


def test_catalog_article_read_flag_ignores_dwell_time(client: TestClient, test_user: tuple):
    user, headers = test_user
    with Session(engine) as session:
        cid, aid = _seed_grammar_article(session)
        session.add(
            UserGrammar(
                user_id=int(user.id),
                grammar_catalog_id=aid,
                is_favorite=False,
                is_read=False,
                total_read_seconds=120,
                session_started_at=None,
            )
        )
        session.commit()

    cat = client.get(
        "/api/v1/grammar-catalog",
        params={
            "learning_language_code": "en",
            "native_language_code": "en",
        },
        headers=headers,
    )
    assert cat.status_code == 200
    feats = cat.json()["features"]
    row = next(f for f in feats if f["id"] == cid)
    assert row["article_read"] is False


def test_get_article_includes_id(client: TestClient, test_user: tuple):
    _, headers = test_user
    with Session(engine) as session:
        cid, aid = _seed_grammar_article(session)

    r = client.get(
        f"/api/v1/grammar-catalog/{cid}/article",
        params={"language_code": "en"},
        headers=headers,
    )
    assert r.status_code == 200
    data = r.json()
    assert data["id"] == aid
    assert "total_read_seconds" in data
    assert "article_read" in data
    assert data["quiz"] is None


def test_get_article_includes_quiz(client: TestClient, test_user: tuple):
    _, headers = test_user
    quiz = {
        "version": 1,
        "weight": "light",
        "questions": [
            {
                "id": "it-def-art-c1-01",
                "chapter": 1,
                "type": "mcq",
                "prompt": "Which form is feminine?",
                "explain": "la is feminine singular.",
                "choices": [
                    {"id": "a", "text": "il"},
                    {"id": "b", "text": "la"},
                    {"id": "c", "text": "i"},
                    {"id": "d", "text": "gli"},
                ],
                "correct_id": "b",
            }
        ],
    }
    with Session(engine) as session:
        cid, aid = _seed_grammar_article(session)
        catalog = session.get(GrammarCatalog, cid)
        assert catalog is not None
        replace_quiz_for_catalog(session, catalog, quiz)
        session.commit()

    r = client.get(
        f"/api/v1/grammar-catalog/{cid}/article",
        params={"language_code": "en"},
        headers=headers,
    )
    assert r.status_code == 200
    data = r.json()
    assert data["id"] == aid
    assert data["quiz"]["weight"] == "light"
    question = data["quiz"]["questions"][0]
    assert isinstance(question["id"], int)
    assert question["slug"] == "it-def-art-c1-01"
    assert question["correct_id"] == "b"
    assert question["grammar_catalog_id"] == cid


def test_patch_grammar_article_read(client: TestClient, test_user: tuple):
    _, headers = test_user
    with Session(engine) as session:
        cid, aid = _seed_grammar_article(session)

    r = client.patch(
        f"/api/v1/grammar-catalog/articles/{aid}/read",
        headers=headers,
        json={"is_read": True},
    )
    assert r.status_code == 200
    data = r.json()
    assert data["grammar_article_id"] == aid
    assert data["article_read"] is True
    assert data["total_read_seconds"] == 0

    cat = client.get(
        "/api/v1/grammar-catalog",
        params={
            "learning_language_code": "en",
            "native_language_code": "en",
        },
        headers=headers,
    )
    assert cat.status_code == 200
    feats = cat.json()["features"]
    row = next(f for f in feats if f["id"] == cid)
    assert row["article_read"] is True

    r2 = client.patch(
        f"/api/v1/grammar-catalog/articles/{aid}/read",
        headers=headers,
        json={"is_read": False},
    )
    assert r2.status_code == 200
    assert r2.json()["article_read"] is False
    assert r2.json()["total_read_seconds"] == 0

    cat2 = client.get(
        "/api/v1/grammar-catalog",
        params={
            "learning_language_code": "en",
            "native_language_code": "en",
        },
        headers=headers,
    )
    row2 = next(f for f in cat2.json()["features"] if f["id"] == cid)
    assert row2["article_read"] is False


def test_reading_stop_creates_duration_event(client: TestClient, test_user: tuple):
    user, headers = test_user
    with Session(engine) as session:
        _cid, aid = _seed_grammar_article(session)

    start_resp = client.post(
        f"/api/v1/grammar-catalog/articles/{aid}/reading/start",
        headers=headers,
    )
    assert start_resp.status_code == 200

    with Session(engine) as session:
        row = session.exec(
            select(UserGrammar).where(
                UserGrammar.user_id == user.id,
                UserGrammar.grammar_catalog_id == aid,
            )
        ).first()
        assert row is not None
        row.session_started_at = datetime.utcnow() - timedelta(seconds=120)
        session.add(row)
        session.commit()

    stop_resp = client.post(
        f"/api/v1/grammar-catalog/articles/{aid}/reading/stop",
        headers=headers,
    )
    assert stop_resp.status_code == 200
    assert stop_resp.json()["article_read"] is False
    assert stop_resp.json()["total_read_seconds"] >= 100

    with Session(engine) as session:
        events = session.exec(
            select(UserGrammarReadEvent).where(
                UserGrammarReadEvent.user_id == user.id,
                UserGrammarReadEvent.grammar_catalog_id == aid,
            )
        ).all()
        assert len(events) == 1
        assert events[0].duration_seconds >= 100
        assert events[0].learning_language == "en"


def test_reading_stop_without_credit_writes_event_but_does_not_mark_read(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    with Session(engine) as session:
        _cid, aid = _seed_grammar_article(session)

    start_resp = client.post(
        f"/api/v1/grammar-catalog/articles/{aid}/reading/start",
        headers=headers,
        json={"credit_read_seconds": False},
    )
    assert start_resp.status_code == 200
    assert start_resp.json()["article_read"] is False

    with Session(engine) as session:
        row = session.exec(
            select(UserGrammar).where(
                UserGrammar.user_id == user.id,
                UserGrammar.grammar_catalog_id == aid,
            )
        ).first()
        assert row is not None
        row.session_started_at = datetime.utcnow() - timedelta(seconds=120)
        session.add(row)
        session.commit()

    stop_resp = client.post(
        f"/api/v1/grammar-catalog/articles/{aid}/reading/stop",
        headers=headers,
        json={"credit_read_seconds": False},
    )
    assert stop_resp.status_code == 200
    assert stop_resp.json()["total_read_seconds"] == 0
    assert stop_resp.json()["article_read"] is False

    with Session(engine) as session:
        events = session.exec(
            select(UserGrammarReadEvent).where(
                UserGrammarReadEvent.user_id == user.id,
                UserGrammarReadEvent.grammar_catalog_id == aid,
            )
        ).all()
        assert len(events) == 1
        assert events[0].duration_seconds >= 100


def test_patch_read_flushes_open_session_as_event(client: TestClient, test_user: tuple):
    user, headers = test_user
    with Session(engine) as session:
        _cid, aid = _seed_grammar_article(session)

    start_resp = client.post(
        f"/api/v1/grammar-catalog/articles/{aid}/reading/start",
        headers=headers,
    )
    assert start_resp.status_code == 200

    with Session(engine) as session:
        row = session.exec(
            select(UserGrammar).where(
                UserGrammar.user_id == user.id,
                UserGrammar.grammar_catalog_id == aid,
            )
        ).first()
        assert row is not None
        row.session_started_at = datetime.utcnow() - timedelta(seconds=90)
        session.add(row)
        session.commit()

    patch_resp = client.patch(
        f"/api/v1/grammar-catalog/articles/{aid}/read",
        headers=headers,
        json={"is_read": True},
    )
    assert patch_resp.status_code == 200
    assert patch_resp.json()["article_read"] is True

    with Session(engine) as session:
        events = session.exec(
            select(UserGrammarReadEvent).where(
                UserGrammarReadEvent.user_id == user.id,
                UserGrammarReadEvent.grammar_catalog_id == aid,
            )
        ).all()
        assert len(events) == 1
        assert events[0].duration_seconds >= 80
        row = session.exec(
            select(UserGrammar).where(
                UserGrammar.user_id == user.id,
                UserGrammar.grammar_catalog_id == aid,
            )
        ).first()
        assert row is not None
        assert row.session_started_at is None
        assert row.is_read is True


def test_get_article_without_body_returns_catalog_metadata(
    client: TestClient, test_user: tuple
):
    _, headers = test_user
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()
        gc = GrammarCatalog(
            native_language_code="en",
            learning_language_code="en",
            name="g.pending.feature",
            description="YAML native blurb about this feature.",
            example="e",
            cefr="A1",
            step=2,
        )
        session.add(gc)
        session.commit()
        session.refresh(gc)
        cid = int(gc.id)

    r = client.get(
        f"/api/v1/grammar-catalog/{cid}/article",
        params={"language_code": "en"},
        headers=headers,
    )
    assert r.status_code == 200
    data = r.json()
    assert data["id"] == cid
    assert data["title"] == "Feature"
    assert data["description"] == "YAML native blurb about this feature."
    assert data["text"] == ""
    assert data["article_read"] is False
