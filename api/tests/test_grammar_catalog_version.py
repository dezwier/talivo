"""Grammar catalog model versioning: pin, overlay, onboard, unique (pair, name, model)."""
from __future__ import annotations

from datetime import datetime, timedelta
import uuid

import pytest
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import grammar_articles, grammar_catalog as grammar_catalog_job
from app.models.grammar_catalog import GrammarCatalog
from app.models.language import Language
from app.models.models import User, UserGrammar, UserGrammarCatalog
from app.services.grammar_catalog_service.catalog_upsert import upsert_catalog_for_pair
from app.services.grammar_catalog_service.pair import GrammarPair
from app.services.grammar_catalog_service.quiz import replace_quiz_for_catalog


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _add_catalog(
    session: Session,
    *,
    name: str,
    model: str,
    time_inserted: datetime,
    text: str | None = None,
    title: str | None = None,
    article_description: str | None = None,
    native: str = "en",
    learning: str = "it",
) -> GrammarCatalog:
    row = GrammarCatalog(
        native_language_code=native,
        learning_language_code=learning,
        name=name,
        description="desc",
        example="ex",
        cefr="A1",
        step=1,
        model=model,
        time_inserted=time_inserted,
        title=title,
        article_description=article_description,
        text=text,
        article_model=model if text else None,
        article_time_inserted=time_inserted if text else None,
    )
    session.add(row)
    session.flush()
    return row


def _quiz_payload() -> dict:
    return {
        "weight": "standard",
        "questions": [
            {
                "id": "q1",
                "chapter": 1,
                "type": "mcq",
        "prompt": "Pick one",
                "explain": "Because.",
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


def test_catalog_unique_is_pair_name_and_model(client):
    old = datetime(2024, 1, 1)
    new = datetime(2026, 1, 1)
    with Session(engine) as session:
        _ensure_lang(session, "en", "English")
        _ensure_lang(session, "it", "Italian")
        _add_catalog(session, name="syntax.articles", model="old-model", time_inserted=old)
        _add_catalog(session, name="syntax.articles", model="new-model", time_inserted=new)
        session.commit()
        session.add(
            GrammarCatalog(
                native_language_code="en",
                learning_language_code="it",
                name="syntax.articles",
                description="dup",
                example="ex",
                cefr="A1",
                step=1,
                model="new-model",
                time_inserted=new,
            )
        )
        with pytest.raises(IntegrityError):
            session.commit()


def test_first_authenticated_list_pins_latest_and_anonymous_uses_latest(
    client, test_user
):
    user, headers = test_user
    old = datetime(2024, 1, 1)
    new = datetime(2026, 6, 1)
    with Session(engine) as session:
        _ensure_lang(session, "en", "English")
        _ensure_lang(session, "it", "Italian")
        old_row = _add_catalog(
            session, name="syntax.articles", model="old-model", time_inserted=old
        )
        new_row = _add_catalog(
            session, name="syntax.articles", model="new-model", time_inserted=new
        )
        session.commit()
        old_id, new_id = int(old_row.id), int(new_row.id)

    anon = client.get(
        "/api/v1/grammar-catalog",
        params={"learning_language_code": "it", "native_language_code": "en"},
    )
    assert anon.status_code == 200
    anon_body = anon.json()
    assert anon_body["catalog_model"] == "new-model"
    assert anon_body["latest_catalog_model"] == "new-model"
    assert anon_body["catalog_models"] == ["new-model", "old-model"]
    assert anon_body["update_available"] is False
    assert {f["id"] for f in anon_body["features"]} == {new_id}

    first = client.get(
        "/api/v1/grammar-catalog",
        params={"learning_language_code": "it", "native_language_code": "en"},
        headers=headers,
    )
    assert first.status_code == 200
    body = first.json()
    assert body["catalog_model"] == "new-model"
    assert body["update_available"] is False
    assert {f["id"] for f in body["features"]} == {new_id}

    with Session(engine) as session:
        pin = session.exec(
            select(UserGrammarCatalog).where(
                UserGrammarCatalog.user_id == user.id,
                UserGrammarCatalog.native_language_code == "en",
                UserGrammarCatalog.learning_language_code == "it",
            )
        ).one()
        assert pin.model == "new-model"


def test_list_stays_on_pinned_model_until_onboard(client, test_user):
    user, headers = test_user
    old = datetime(2024, 1, 1)
    new = datetime(2026, 6, 1)
    with Session(engine) as session:
        _ensure_lang(session, "en", "English")
        _ensure_lang(session, "it", "Italian")
        old_row = _add_catalog(
            session,
            name="syntax.articles",
            model="old-model",
            time_inserted=old,
            title="Old title",
        )
        session.commit()
        old_id = int(old_row.id)

    pinned = client.get(
        "/api/v1/grammar-catalog",
        params={"learning_language_code": "it", "native_language_code": "en"},
        headers=headers,
    )
    assert pinned.status_code == 200
    assert pinned.json()["catalog_model"] == "old-model"
    assert pinned.json()["update_available"] is False

    with Session(engine) as session:
        new_row = _add_catalog(
            session,
            name="syntax.articles",
            model="new-model",
            time_inserted=new,
            title="New title",
            article_description="New blurb",
            text="New body",
        )
        session.commit()
        new_id = int(new_row.id)

    listed = client.get(
        "/api/v1/grammar-catalog",
        params={"learning_language_code": "it", "native_language_code": "en"},
        headers=headers,
    )
    assert listed.status_code == 200
    body = listed.json()
    assert body["catalog_model"] == "old-model"
    assert body["latest_catalog_model"] == "new-model"
    assert body["catalog_models"] == ["new-model", "old-model"]
    assert body["update_available"] is True
    features = body["features"]
    assert len(features) == 1
    assert features[0]["id"] == old_id
    assert features[0]["article_title"] == "New title"
    assert features[0]["article_description"] == "New blurb"

    article = client.get(
        f"/api/v1/grammar-catalog/{old_id}/article",
        params={"language_code": "en"},
        headers=headers,
    )
    assert article.status_code == 200
    article_body = article.json()
    assert article_body["id"] == old_id
    assert article_body["title"] == "New title"
    assert article_body["text"] == "New body"

    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.lang_native = "en"
        db_user.lang_learning = "it"
        session.add(db_user)
        session.add(
            UserGrammar(
                user_id=int(user.id),
                grammar_catalog_id=old_id,
                is_favorite=True,
                is_read=True,
                total_read_seconds=40,
            )
        )
        session.commit()

    onboard = client.post("/api/v1/grammar-catalog/onboard", headers=headers)
    assert onboard.status_code == 200
    onboard_body = onboard.json()
    assert onboard_body["catalog_model"] == "new-model"
    assert onboard_body["update_available"] is False
    assert {f["id"] for f in onboard_body["features"]} == {new_id}
    fav = next(f for f in onboard_body["features"] if f["id"] == new_id)
    assert fav["article_favorite"] is True
    assert fav["article_read"] is True

    with Session(engine) as session:
        remapped = session.exec(
            select(UserGrammar).where(
                UserGrammar.user_id == user.id,
                UserGrammar.grammar_catalog_id == new_id,
            )
        ).one()
        assert remapped.is_favorite is True
        assert remapped.is_read is True
        assert remapped.total_read_seconds == 40
        leftover = session.exec(
            select(UserGrammar).where(
                UserGrammar.user_id == user.id,
                UserGrammar.grammar_catalog_id == old_id,
            )
        ).first()
        assert leftover is None

    back = client.post(
        "/api/v1/grammar-catalog/onboard",
        headers=headers,
        json={"model": "old-model"},
    )
    assert back.status_code == 200
    back_body = back.json()
    assert back_body["catalog_model"] == "old-model"
    assert {f["id"] for f in back_body["features"]} == {old_id}


def test_article_overlay_uses_latest_quiz(client, test_user):
    user, headers = test_user
    old = datetime(2024, 1, 1)
    new = datetime(2026, 6, 1)
    with Session(engine) as session:
        _ensure_lang(session, "en", "English")
        _ensure_lang(session, "it", "Italian")
        old_row = _add_catalog(
            session,
            name="syntax.articles",
            model="old-model",
            time_inserted=old,
            text="old body",
            title="Old",
        )
        new_row = _add_catalog(
            session,
            name="syntax.articles",
            model="new-model",
            time_inserted=new,
            text="new body",
            title="New",
        )
        replace_quiz_for_catalog(session, new_row, _quiz_payload())
        session.commit()
        old_id = int(old_row.id)

        pin = UserGrammarCatalog(
            user_id=int(user.id),
            native_language_code="en",
            learning_language_code="it",
            model="old-model",
            time_inserted=old,
        )
        session.add(pin)
        session.commit()

    article = client.get(
        f"/api/v1/grammar-catalog/{old_id}/article",
        params={"language_code": "en"},
        headers=headers,
    )
    assert article.status_code == 200
    quiz = article.json()["quiz"]
    assert quiz is not None
    assert quiz["questions"]
    assert quiz["questions"][0]["prompt"] == "Pick one"


def test_already_present_is_scoped_to_model(client):
    pair = GrammarPair(native="nl", learning="it")
    with Session(engine) as session:
        _ensure_lang(session, "nl", "Dutch")
        _ensure_lang(session, "it", "Italian")
        _add_catalog(
            session,
            name="syntax.articles",
            model="old-model",
            time_inserted=datetime(2024, 1, 1),
            native="nl",
            learning="it",
        )
        session.commit()
        assert grammar_catalog_job._already_present(session, pair, "old-model") is not None
        assert grammar_catalog_job._already_present(session, pair, "new-model") is None


def test_upsert_overwrite_does_not_delete_other_models(client, test_user):
    old = datetime(2024, 1, 1)
    with Session(engine) as session:
        _ensure_lang(session, "en", "English")
        _ensure_lang(session, "it", "Italian")
        _add_catalog(
            session,
            name="syntax.articles.old",
            model="old-model",
            time_inserted=old,
        )
        _add_catalog(
            session,
            name="syntax.articles.new",
            model="new-model",
            time_inserted=datetime(2026, 1, 1),
        )
        session.commit()
        upsert_catalog_for_pair(
            session,
            GrammarPair(native="en", learning="it"),
            [(1, "syntax.articles.replaced", "d", "e", "A1")],
            overwrite=True,
            model="new-model",
        )
        names_by_model = {
            (row.model, row.name)
            for row in session.exec(
                select(GrammarCatalog).where(
                    GrammarCatalog.native_language_code == "en",
                    GrammarCatalog.learning_language_code == "it",
                )
            ).all()
        }
        assert ("old-model", "syntax.articles.old") in names_by_model
        assert ("new-model", "syntax.articles.replaced") in names_by_model
        assert ("new-model", "syntax.articles.new") not in names_by_model


def test_article_candidates_are_current_model_only(client):
    with Session(engine) as session:
        _ensure_lang(session, "en", "English")
        _ensure_lang(session, "it", "Italian")
        _add_catalog(
            session,
            name="syntax.old",
            model="old-model",
            time_inserted=datetime(2024, 1, 1),
        )
        current = _add_catalog(
            session,
            name="syntax.new",
            model="new-model",
            time_inserted=datetime(2026, 1, 1),
        )
        session.commit()
        pair = GrammarPair(native="en", learning="it")
        features = grammar_articles._fetch_features(
            session, pairs=[pair], model="new-model"
        )
        assert {f["id"] for f in features} == {int(current.id)}
        assert features[0]["model"] == "new-model"
        assert grammar_articles._is_candidate(features[0], overwrite=False) is True
        all_models = {
            f["model"]
            for f in grammar_articles._fetch_features(
                session, pairs=[pair], model=None
            )
        }
        assert all_models == {"old-model", "new-model"}


def test_article_job_calls_catalog_generation_model(client, monkeypatch):
    client.get("/health")
    with Session(engine) as session:
        _ensure_lang(session, "en", "English")
        _ensure_lang(session, "it", "Italian")
        old = _add_catalog(
            session,
            name="syntax.old",
            model="old-model",
            time_inserted=datetime(2024, 1, 1),
        )
        new = _add_catalog(
            session,
            name="syntax.new",
            model="gemini-3.1-pro-preview",
            time_inserted=datetime(2026, 1, 1),
        )
        session.add(
            User(
                username=f"ver_u_{uuid.uuid4().hex[:8]}",
                email=f"ver_u_{uuid.uuid4().hex[:8]}@test.local",
                password=User.hash_password("pw"),
                lang_native="en",
                lang_learning="it",
            )
        )
        session.commit()
        old_id = int(old.id)
        new_id = int(new.id)

    seen: dict[str, str] = {}

    def _fake(**kwargs):
        seen["model"] = kwargs["model_name"]
        return (
            {
                "description": "Short EN",
                "text": "Article body",
                "feature_title": "Job title",
            },
            {"total_tokens": 3, "cost_usd": 0.0},
        )

    monkeypatch.setattr(grammar_articles, "call_gemini_api", _fake)
    monkeypatch.setattr(
        grammar_articles,
        "get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )

    with Session(engine) as session:
        grammar_articles.run(
            session,
            overwrite=False,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name=None,
        )

    assert seen["model"] == "gemini-3.1-pro-preview"
    with Session(engine) as session:
        old_row = session.get(GrammarCatalog, old_id)
        new_row = session.get(GrammarCatalog, new_id)
        assert old_row is not None and not (old_row.text or "").strip()
        assert new_row is not None
        assert new_row.text == "Article body"
        assert new_row.article_model == "gemini-3.1-pro-preview"
