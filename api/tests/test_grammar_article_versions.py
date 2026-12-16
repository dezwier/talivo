"""Grammar articles and quizzes keep a version per text model; a user sees their pick,
older versions as the fallback."""
from __future__ import annotations

import pytest
from factories import bearer, ensure_lang, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import grammar_article_quiz, grammar_articles
from app.models.grammar_article import GrammarArticle
from app.models.grammar_question import GrammarQuestion
from app.models.models import GrammarCatalog, User
from app.models.user_grammar_question import UserGrammarQuestion
from app.services import ai_model_service
from app.services.grammar_catalog_service import practice_quiz
from app.services.grammar_catalog_service.article_generate import (
    apply_article_llm_output,
)
from app.services.grammar_catalog_service.guide_queue import (
    fetch_rows,
    is_candidate,
    lesson_state,
    quiz_state,
)
from app.services.grammar_catalog_service.pair import GrammarPair
from app.services.grammar_catalog_service.quiz import (
    count_practice_questions,
    insert_quiz_for_catalog,
)
from app.services.user_grammar_service import record_question_answer

NEW, OLD = "gpt-6.1-terra", "gpt-5-mini"

# The admin's list, newest first; a test reorders it as the admin would.
ADMIN_ORDER = [NEW, OLD]


def admin_puts_first(model: str | None) -> None:
    """The admin's list with ``model`` on top (None: back to newest first)."""
    ADMIN_ORDER[:] = [NEW, OLD] if model is None else [model] + [m for m in (NEW, OLD) if m != model]



@pytest.fixture
def two_text_models(monkeypatch):
    ADMIN_ORDER[:] = [NEW, OLD]
    monkeypatch.setattr(ai_model_service, "admin_models", lambda kind: list(ADMIN_ORDER))
    for where in (
        "app.services.grammar_catalog_service.article_versions.admin_models",
        "app.services.grammar_catalog_service.guide_queue.admin_models",
    ):
        monkeypatch.setattr(where, lambda kind: list(ADMIN_ORDER))
    for where in (
        "app.services.ai_model_service.current_model",
        "app.services.grammar_catalog_service.article_versions.current_model",
        "app.services.grammar_catalog_service.guide_queue.current_model",
    ):
        monkeypatch.setattr(where, lambda kind: NEW)


def _mcq(qid: str, kind: str = "practice") -> dict:
    return {
        "id": qid, "chapter": 1, "type": "mcq", "kind": kind, "prompt": f"Prompt {qid}", "explain": "",
        "choices": [{"id": c, "text": c.upper()} for c in "abcd"], "correct_id": "b",
    }


def _article(text: str, title: str = "Articles") -> dict:
    return {"description": f"About {title}.", "text": text, "feature_title": title}


def _seed_old() -> tuple[int, int]:
    """A catalog row whose article and quiz were written by OLD, and a learner on the pair."""
    with Session(engine) as session:
        ensure_lang(session, "en", "English")
        ensure_lang(session, "it", "Italian")
        catalog = GrammarCatalog(
            native_language_code="en", learning_language_code="it", name="syntax.articles",
            description="Blurb", example="Ciao.", cefr="A1", step=1,
        )
        session.add(catalog)
        session.commit()
        apply_article_llm_output(session, catalog, _article("## Old\n\nOld body.", "Old title"), OLD, clear_quiz=True)
        insert_quiz_for_catalog(
            session, catalog, {"weight": "standard", "questions": [_mcq("t1", "theory"), _mcq("p1")]}, model=OLD,
        )
        user = make_user(session, lang_native="en", lang_learning="it")
        session.commit()
        return int(catalog.id), int(user.id)


def _fake_llm(monkeypatch, module, payload: dict, model: str = NEW) -> list[str]:
    prompts: list[str] = []

    def fake(**kwargs):
        prompts.append(kwargs.get("prompt") or "")
        return payload, {"total_tokens": 1, "cost_usd": 0.0, "model_name": model}

    monkeypatch.setattr(module, "call_llm_json", fake)
    return prompts


def _run(job, **kw) -> None:
    with Session(engine) as session:
        job.run(session, overwrite=False, pairs=["en-it"], native=None, learning=None, **kw)


def _get_article(client, catalog_id: int, user_id: int) -> dict:
    r = client.get(f"/api/v1/grammar-catalog/{catalog_id}/article?language_code=en", headers=bearer(user_id))
    assert r.status_code == 200, r.text
    return r.json()


@pytest.mark.usefixtures("two_text_models")
def test_rerun_adds_new_models_article_and_quiz_next_to_the_old_ones(client, monkeypatch):
    client.get("/health")
    catalog_id, user_id = _seed_old()
    with Session(engine) as session:
        old_q_id = int(session.exec(select(GrammarQuestion.id).where(GrammarQuestion.slug == "p1")).one())
        record_question_answer(session, user_id=user_id, grammar_question_id=old_q_id, succeeded=True)

    # The daily run adds NEW's article (an older model's lesson is a candidate, after the
    # missing ones); OLD's article, quiz and the answer stay.
    _fake_llm(monkeypatch, grammar_articles, _article("## New\n\nNew body.", "New title"))
    _run(grammar_articles)
    with Session(engine) as session:
        versions = {v.model: v for v in session.exec(select(GrammarArticle)).all()}
        assert set(versions) == {OLD, NEW}
        assert versions[OLD].text == "## Old\n\nOld body." and versions[OLD].quiz_weight == "standard"
        assert versions[NEW].quiz_weight is None
        assert len(session.exec(select(UserGrammarQuestion)).all()) == 1
        assert session.get(GrammarCatalog, catalog_id).text == "## New\n\nNew body."  # the mirror
    _run(grammar_articles)  # nothing left to make
    with Session(engine) as session:
        assert len(session.exec(select(GrammarArticle)).all()) == 2

    # Newest: NEW's article, OLD's quiz until NEW has one.
    body = _get_article(client, catalog_id, user_id)
    assert (body["title"], body["text"]) == ("New title", "## New\n\nNew body.")
    assert [q["slug"] for q in body["quiz"]["questions"]] == ["t1", "p1"]

    # The quiz job makes NEW's quiz from NEW's article, reusing slugs freely.
    prompts = _fake_llm(
        monkeypatch, grammar_article_quiz, {"weight": "light", "questions": [_mcq("p1"), _mcq("p2")]},
    )
    _run(grammar_article_quiz)
    assert "New body." in prompts[0] and "Old body." not in prompts[0]
    with Session(engine) as session:
        rows = session.exec(select(GrammarQuestion.llm_model, GrammarQuestion.slug)).all()
        assert sorted(rows) == sorted([(OLD, "t1"), (OLD, "p1"), (NEW, "p1"), (NEW, "p2")])
        assert session.get(GrammarArticle, (catalog_id, NEW)).quiz_weight == "light"
    _run(grammar_article_quiz)  # both versions have a quiz now
    with Session(engine) as session:
        assert len(session.exec(select(GrammarQuestion)).all()) == 4

    body = _get_article(client, catalog_id, user_id)
    assert body["quiz"]["weight"] == "light"
    assert [q["slug"] for q in body["quiz"]["questions"]] == ["p1", "p2"]

    # A user who picked OLD keeps OLD's article and quiz.
    admin_puts_first(OLD)
    body = _get_article(client, catalog_id, user_id)
    assert (body["title"], body["text"]) == ("Old title", "## Old\n\nOld body.")
    assert body["quiz"]["weight"] == "standard"
    assert [q["slug"] for q in body["quiz"]["questions"]] == ["t1", "p1"]
    assert body["quiz"]["questions"][1]["id"] == old_q_id


@pytest.mark.usefixtures("two_text_models")
def test_practice_draws_from_and_tops_up_the_users_set(client, monkeypatch):
    client.get("/health")
    catalog_id, user_id = _seed_old()
    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        apply_article_llm_output(session, catalog, _article("## New\n\nNew body."), NEW, clear_quiz=True)
        insert_quiz_for_catalog(session, catalog, {"weight": "standard", "questions": [_mcq("n1")]}, model=NEW)
        session.commit()
    enqueued: list[tuple[int, str | None]] = []

    async def fake_enqueue(cid: int, model: str | None = None) -> str:
        enqueued.append((cid, model))
        return "job"

    monkeypatch.setattr("app.api.v1.endpoints.grammar_catalog.jq.enqueue_grammar_practice_quiz_job", fake_enqueue)

    def practice() -> list[str]:
        r = client.post(f"/api/v1/grammar-catalog/{catalog_id}/practice-session", headers=bearer(user_id), json={})
        assert r.status_code == 200, r.text
        return [q["slug"] for q in r.json()["questions"]]

    assert practice() == ["n1"]
    assert enqueued == [(catalog_id, NEW)]
    admin_puts_first(OLD)
    assert practice() == ["p1"]
    assert enqueued[-1] == (catalog_id, OLD)

    # The top-up appends to OLD's set, from OLD's article.
    prompts = _fake_llm(monkeypatch, practice_quiz, {"weight": "standard", "questions": [_mcq("p9")]})
    monkeypatch.setattr(practice_quiz, "engine", engine)
    assert practice_quiz.generate_and_append_practice_questions(catalog_id, OLD) == 1
    assert "Old body." in prompts[0]
    with Session(engine) as session:
        assert count_practice_questions(session, catalog_id, OLD) == 2
        assert count_practice_questions(session, catalog_id, NEW) == 1
        assert count_practice_questions(session, catalog_id) == 2  # the admin's first: OLD's set
    admin_puts_first(None)
    with Session(engine) as session:
        assert count_practice_questions(session, catalog_id) == 1  # newest: NEW's set


@pytest.mark.usefixtures("two_text_models")
def test_an_article_by_a_model_off_the_list_still_shows(client):
    client.get("/health")
    with Session(engine) as session:
        ensure_lang(session, "en", "English")
        ensure_lang(session, "it", "Italian")
        catalog = GrammarCatalog(
            native_language_code="en", learning_language_code="it", name="syntax.gemini",
            description="Blurb", example="Ciao.", cefr="A1", step=1,
        )
        session.add(catalog)
        session.commit()
        apply_article_llm_output(session, catalog, _article("Gemini body."), "gemini-2.5-pro", clear_quiz=True)
        user = make_user(session, lang_native="en", lang_learning="it")
        session.commit()
        catalog_id, user_id = int(catalog.id), int(user.id)
    assert _get_article(client, catalog_id, user_id)["text"] == "Gemini body."


@pytest.mark.usefixtures("two_text_models")
def test_lesson_candidates_lack_the_current_models_article(client):
    client.get("/health")
    catalog_id, _user_id = _seed_old()
    with Session(engine) as session:
        features = fetch_rows(session, pairs=[GrammarPair(native="en", learning="it")])
    feat = next(f for f in features if f["id"] == catalog_id)
    assert feat["versions"] == {OLD: True}
    assert lesson_state(feat["versions"]) == "older"
    assert quiz_state(feat["versions"]) == "older"
    assert is_candidate("lesson", feat["versions"]) is True
    # The quiz waits for NEW's article: OLD's, the one users read now, has its quiz.
    assert is_candidate("quiz", feat["versions"]) is False
    assert is_candidate("lesson", {NEW: False, OLD: True}) is False
    assert is_candidate("quiz", {NEW: False, OLD: True}) is True
