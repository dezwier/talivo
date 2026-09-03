"""Admin grammar pair overview for the Guides tab."""
from __future__ import annotations

from datetime import datetime
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.core.security import create_access_token
from app.models.grammar_catalog import GrammarCatalog
from app.models.language import Language
from app.models.models import User
from app.models.user_grammar import UserGrammar
from app.services.grammar_catalog_service.quiz import replace_quiz_for_catalog


def _admin_headers(session: Session) -> dict:
    suf = uuid.uuid4().hex[:8]
    admin = User(
        username=f"admin_gpo_{suf}",
        email=f"admin_gpo_{suf}@example.com",
        password=User.hash_password("password123"),
        lang_native="en",
        lang_learning="",
        is_admin=True,
    )
    session.add(admin)
    session.commit()
    session.refresh(admin)
    token = create_access_token(data={"sub": str(admin.id)})
    return {"Authorization": f"Bearer {token}"}


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _add_user(session: Session, *, native: str, learning: str) -> User:
    suf = uuid.uuid4().hex[:8]
    user = User(
        username=f"gpo_u_{suf}",
        email=f"gpo_u_{suf}@test.local",
        password=User.hash_password("pw"),
        lang_native=native,
        lang_learning=learning,
        is_admin=False,
    )
    session.add(user)
    session.flush()
    return user


def _add_catalog(
    session: Session,
    *,
    native: str,
    learning: str,
    name: str,
    cefr: str,
    text: str | None = None,
) -> GrammarCatalog:
    row = GrammarCatalog(
        native_language_code=native,
        learning_language_code=learning,
        name=name,
        description="d",
        example="e",
        cefr=cefr,
        step=1,
        title="T" if text else None,
        article_description="D" if text else None,
        text=text,
    )
    session.add(row)
    session.flush()
    return row


def _quiz_payload(question_count: int) -> dict:
    questions = [
        {
            "id": f"mcq-{i}",
            "chapter": 1,
            "type": "mcq",
            "prompt": f"Prompt {i}",
            "explain": "Because.",
            "choices": [
                {"id": "a", "text": "il"},
                {"id": "b", "text": "la"},
                {"id": "c", "text": "i"},
                {"id": "d", "text": "gli"},
            ],
            "correct_id": "b",
        }
        for i in range(question_count)
    ]
    return {"weight": "standard", "questions": questions}


def test_grammar_pair_overview_counts_and_cefr_filter(client: TestClient):
    client.get("/health")
    with Session(engine) as session:
        headers = _admin_headers(session)
        _ensure_lang(session, "en", "English (British)")
        _ensure_lang(session, "it", "Italian")
        _ensure_lang(session, "nl", "Dutch")
        _ensure_lang(session, "fr", "French")
        _add_user(session, native="en", learning="it")
        en_reader = _add_user(session, native="en", learning="it")
        nl_reader = _add_user(session, native="nl", learning="it")
        _add_user(session, native="fr", learning="it")
        en_it_a1 = _add_catalog(
            session,
            native="en",
            learning="it",
            name="syntax.articles.a1",
            cefr="A1",
            text="Article body",
        )
        en_it_b1 = _add_catalog(
            session,
            native="en",
            learning="it",
            name="syntax.articles.b1",
            cefr="B1",
            text=None,
        )
        nl_it_a1 = _add_catalog(
            session,
            native="nl",
            learning="it",
            name="syntax.articles.nl",
            cefr="A1",
            text=None,
        )
        replace_quiz_for_catalog(session, en_it_a1, _quiz_payload(2))
        session.add(
            UserGrammar(
                user_id=int(en_reader.id),
                grammar_catalog_id=int(en_it_a1.id),
                is_read=True,
            )
        )
        session.add(
            UserGrammar(
                user_id=int(en_reader.id),
                grammar_catalog_id=int(en_it_b1.id),
                is_read=False,
                total_read_seconds=120,
            )
        )
        session.add(
            UserGrammar(
                user_id=int(nl_reader.id),
                grammar_catalog_id=int(nl_it_a1.id),
                is_read=True,
            )
        )
        session.commit()

    response = client.get(
        "/api/v1/admin/analytics/grammar-pair-overview",
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    by_key = {(row["pair_key"], row["cefr"]): row for row in data["rows"]}
    assert list(data["rows"]) == sorted(
        data["rows"],
        key=lambda row: (
            -row["user_count"],
            -row["read_count"],
            {"A1": 0, "A2": 1, "B1": 2, "B2": 3, "C1": 4, "C2": 5}.get(
                row["cefr"], 99
            ),
            row["pair_key"],
        ),
    )
    en_it_levels = {row["cefr"] for row in data["rows"] if row["pair_key"] == "en-it"}
    assert en_it_levels == {"A1", "B1"}
    assert by_key[("en-it", "A1")]["user_count"] == 1
    assert by_key[("en-it", "A1")]["read_count"] == 1
    assert by_key[("en-it", "A1")]["lesson_count"] == 1
    assert by_key[("en-it", "A1")]["article_count"] == 1
    assert by_key[("en-it", "A1")]["quiz_article_count"] == 1
    assert by_key[("en-it", "A1")]["quiz_question_count"] == 2
    assert by_key[("en-it", "B1")]["user_count"] == 1
    assert by_key[("en-it", "B1")]["read_count"] == 0
    assert by_key[("en-it", "B1")]["lesson_count"] == 1
    assert by_key[("en-it", "B1")]["article_count"] == 0
    assert by_key[("en-it", "B1")]["quiz_article_count"] == 0
    assert by_key[("en-it", "B1")]["quiz_question_count"] == 0
    assert by_key[("nl-it", "A1")]["user_count"] == 1
    assert by_key[("nl-it", "A1")]["read_count"] == 1
    assert by_key[("nl-it", "A1")]["lesson_count"] == 1
    assert by_key[("nl-it", "A1")]["article_count"] == 0
    assert by_key[("nl-it", "A1")]["quiz_article_count"] == 0
    assert by_key[("nl-it", "A1")]["quiz_question_count"] == 0
    assert by_key[("fr-it", "A1")]["user_count"] == 1
    assert by_key[("fr-it", "A1")]["read_count"] == 0
    assert by_key[("fr-it", "A1")]["lesson_count"] == 0
    assert by_key[("fr-it", "A1")]["article_count"] == 0
    assert by_key[("fr-it", "A1")]["quiz_article_count"] == 0
    assert by_key[("fr-it", "A1")]["quiz_question_count"] == 0
    assert "A1" in data["cefr_levels"]
    native_codes = {row["language_code"] for row in data["native_languages"]}
    learning_codes = {row["language_code"] for row in data["learning_languages"]}
    assert {"en", "nl", "fr"} <= native_codes
    assert "it" in learning_codes

    a1 = client.get(
        "/api/v1/admin/analytics/grammar-pair-overview",
        params=[("cefr", "A1")],
        headers=headers,
    )
    assert a1.status_code == 200
    a1_rows = {(row["pair_key"], row["cefr"]): row for row in a1.json()["rows"]}
    assert set(a1_rows) == {("en-it", "A1"), ("nl-it", "A1"), ("fr-it", "A1")}
    assert a1_rows[("en-it", "A1")]["lesson_count"] == 1
    assert a1_rows[("en-it", "A1")]["article_count"] == 1
    assert a1_rows[("en-it", "A1")]["quiz_article_count"] == 1
    assert a1_rows[("en-it", "A1")]["quiz_question_count"] == 2
    assert a1_rows[("en-it", "A1")]["user_count"] == 1
    assert a1_rows[("en-it", "A1")]["read_count"] == 1

    b1 = client.get(
        "/api/v1/admin/analytics/grammar-pair-overview",
        params=[("cefr", "B1")],
        headers=headers,
    )
    assert b1.status_code == 200
    b1_rows = {(row["pair_key"], row["cefr"]): row for row in b1.json()["rows"]}
    assert set(b1_rows) == {("en-it", "B1")}
    assert b1_rows[("en-it", "B1")]["lesson_count"] == 1
    assert b1_rows[("en-it", "B1")]["article_count"] == 0
    assert b1_rows[("en-it", "B1")]["quiz_article_count"] == 0
    assert b1_rows[("en-it", "B1")]["quiz_question_count"] == 0
    assert b1_rows[("en-it", "B1")]["user_count"] == 1
    assert b1_rows[("en-it", "B1")]["read_count"] == 0

    native_en = client.get(
        "/api/v1/admin/analytics/grammar-pair-overview",
        params=[("native_language", "en")],
        headers=headers,
    )
    assert native_en.status_code == 200
    assert {row["pair_key"] for row in native_en.json()["rows"]} == {"en-it"}
    assert {row["cefr"] for row in native_en.json()["rows"]} == {"A1", "B1"}


def test_grammar_pair_overview_counts_only_latest_model(client: TestClient):
    client.get("/health")
    with Session(engine) as session:
        headers = _admin_headers(session)
        _ensure_lang(session, "en", "English (British)")
        _ensure_lang(session, "it", "Italian")
        session.add(
            GrammarCatalog(
                native_language_code="en",
                learning_language_code="it",
                name="syntax.articles",
                description="d",
                example="e",
                cefr="A1",
                step=1,
                model="old-model",
                time_inserted=datetime(2024, 1, 1),
                text="Old body",
            )
        )
        latest = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="syntax.articles",
            description="d",
            example="e",
            cefr="A1",
            step=1,
            model="new-model",
            time_inserted=datetime(2025, 1, 1),
            text="New body",
        )
        session.add(latest)
        session.flush()
        replace_quiz_for_catalog(session, latest, _quiz_payload(2))
        session.commit()

    response = client.get(
        "/api/v1/admin/analytics/grammar-pair-overview",
        headers=headers,
    )
    assert response.status_code == 200
    by_key = {(row["pair_key"], row["cefr"]): row for row in response.json()["rows"]}
    assert by_key[("en-it", "A1")]["lesson_count"] == 1
    assert by_key[("en-it", "A1")]["article_count"] == 1
    assert by_key[("en-it", "A1")]["quiz_article_count"] == 1
    assert by_key[("en-it", "A1")]["quiz_question_count"] == 2
    assert response.json()["models"] == ["new-model", "old-model"]

    old = client.get(
        "/api/v1/admin/analytics/grammar-pair-overview",
        params=[("model", "old-model")],
        headers=headers,
    )
    assert old.status_code == 200
    old_rows = {(row["pair_key"], row["cefr"]): row for row in old.json()["rows"]}
    assert old_rows[("en-it", "A1")]["lesson_count"] == 1
    assert old_rows[("en-it", "A1")]["article_count"] == 1
    assert old_rows[("en-it", "A1")]["quiz_article_count"] == 0
    assert old_rows[("en-it", "A1")]["quiz_question_count"] == 0


def test_grammar_pair_overview_requires_admin(client: TestClient):
    response = client.get("/api/v1/admin/analytics/grammar-pair-overview")
    assert response.status_code in (401, 403)
