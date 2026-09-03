"""Practice-session sampling, append, and generation enqueue."""
from __future__ import annotations

import random
from datetime import timedelta

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.grammar_question import GrammarQuestion
from app.models.models import GrammarCatalog, Language, User, UserGrammarQuestion
from app.services.concept_service.time_windows import user_today_utc_range
from app.services.grammar_catalog_service.practice_quiz import (
    generate_and_append_practice_questions,
    start_course_practice_session,
)
from app.services.grammar_catalog_service.quiz import (
    append_practice_questions_for_catalog,
    assemble_quiz_for_catalog,
    count_practice_questions,
    replace_quiz_for_catalog,
)
from app.services.user_grammar_service import record_question_answer, set_article_read


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _mcq(*, qid: str, chapter: int = 1, kind: str = "practice") -> dict:
    return {
        "id": qid,
        "chapter": chapter,
        "type": "mcq",
        "kind": kind,
        "prompt": f"Prompt {qid}",
        "explain": "la is feminine singular.",
        "choices": [
            {"id": "a", "text": "il"},
            {"id": "b", "text": "la"},
            {"id": "c", "text": "i"},
            {"id": "d", "text": "gli"},
        ],
        "correct_id": "b",
    }


def _seed_article(
    session: Session,
    *,
    questions: list[dict] | None = None,
    text: str = "## Forms\n\nLe and la agree with gender.",
    name: str = "syntax.articles.practice",
    cefr: str = "A1",
    step: int = 1,
) -> int:
    _ensure_lang(session, "it", "Italian")
    _ensure_lang(session, "en", "English (British)")
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code="it",
        name=name,
        description="Feature blurb",
        example="Ciao.",
        cefr=cefr,
        step=step,
        title="Definite articles",
        article_description="How the article works.",
        text=text,
        quiz_weight="standard" if questions else None,
    )
    session.add(catalog)
    session.commit()
    session.refresh(catalog)
    if questions:
        replace_quiz_for_catalog(
            session,
            catalog,
            {"weight": "standard", "questions": questions},
        )
        session.commit()
    return int(catalog.id)


def _patch_enqueue(monkeypatch, enqueued: list[int]) -> None:
    async def fake_enqueue(_redis, catalog_id: int) -> str:
        enqueued.append(catalog_id)
        return f"grammar-practice-quiz-{catalog_id}"

    monkeypatch.setattr(
        "app.api.v1.endpoints.grammar_catalog.jq.enqueue_grammar_practice_quiz_job",
        fake_enqueue,
    )


def test_append_practice_keeps_old_rows_skips_slug_and_caps(client: TestClient):
    client.get("/health")
    with Session(engine) as session:
        catalog_id = _seed_article(
            session,
            questions=[_mcq(qid="theory-1", kind="theory"), _mcq(qid="p-old")],
        )
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        inserted = append_practice_questions_for_catalog(
            session,
            catalog,
            {
                "weight": "standard",
                "questions": [
                    _mcq(qid="p-old"),
                    _mcq(qid="p-new"),
                    _mcq(qid="p-new-2"),
                ],
            },
            max_practice=2,
        )
        session.commit()
        assert inserted == 1
        slugs = session.exec(
            select(GrammarQuestion.slug)
            .where(GrammarQuestion.grammar_catalog_id == catalog_id)
            .order_by(GrammarQuestion.sort_order)
        ).all()
        assert slugs == ["theory-1", "p-old", "p-new"]
        assert catalog.quiz_weight == "standard"
        assembled = assemble_quiz_for_catalog(session, catalog)
        assert assembled is not None
        kinds = {q["slug"]: q.get("kind") for q in assembled["questions"]}
        assert kinds["p-new"] == "practice"


def test_practice_session_requires_auth(client: TestClient):
    r = client.post("/api/v1/grammar-catalog/1/practice-session")
    assert r.status_code in (401, 403)


def test_practice_session_404_without_article(client: TestClient, auth_headers: dict):
    r = client.post(
        "/api/v1/grammar-catalog/999999/practice-session",
        headers=auth_headers,
    )
    assert r.status_code == 404


def test_practice_session_samples_unused_today_and_skips_theory(
    client: TestClient, test_user: tuple, monkeypatch
):
    user, headers = test_user
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    with Session(engine) as session:
        catalog_id = _seed_article(
            session,
            questions=[
                _mcq(qid="t1", kind="theory"),
                _mcq(qid="p1"),
                _mcq(qid="p2"),
                _mcq(qid="p3"),
            ],
        )
        p_rows = session.exec(
            select(GrammarQuestion).where(
                GrammarQuestion.grammar_catalog_id == catalog_id,
                GrammarQuestion.kind == "practice",
            )
        ).all()
        done_id = int(p_rows[0].id)
        record_question_answer(
            session,
            user_id=int(user.id),
            grammar_question_id=done_id,
            succeeded=True,
        )

    r = client.post(
        f"/api/v1/grammar-catalog/{catalog_id}/practice-session",
        headers=headers,
    )
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ready"
    ids = {q["id"] for q in body["questions"]}
    assert done_id not in ids
    assert all(q.get("kind") == "practice" for q in body["questions"])
    assert len(body["questions"]) == 2
    assert enqueued == [catalog_id]


def test_practice_session_ready_when_enqueue_fails(
    client: TestClient, test_user: tuple, monkeypatch
):
    _user, headers = test_user

    async def boom(_redis, catalog_id: int) -> str:
        raise RuntimeError("redis down")

    monkeypatch.setattr(
        "app.api.v1.endpoints.grammar_catalog.jq.enqueue_grammar_practice_quiz_job",
        boom,
    )
    monkeypatch.setattr(
        "app.api.v1.endpoints.grammar_catalog.generate_and_append_practice_questions",
        lambda catalog_id: 0,
    )
    with Session(engine) as session:
        catalog_id = _seed_article(session, questions=[_mcq(qid="p1")])

    r = client.post(
        f"/api/v1/grammar-catalog/{catalog_id}/practice-session",
        headers=headers,
        json={},
    )
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ready"
    assert len(body["questions"]) == 1


def test_practice_session_generating_when_all_done_today(
    client: TestClient, test_user: tuple, monkeypatch
):
    user, headers = test_user
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    with Session(engine) as session:
        catalog_id = _seed_article(session, questions=[_mcq(qid="p1")])
        question = session.exec(
            select(GrammarQuestion).where(
                GrammarQuestion.grammar_catalog_id == catalog_id
            )
        ).first()
        assert question is not None and question.id is not None
        record_question_answer(
            session,
            user_id=int(user.id),
            grammar_question_id=int(question.id),
            succeeded=False,
        )

    r = client.post(
        f"/api/v1/grammar-catalog/{catalog_id}/practice-session",
        headers=headers,
    )
    assert r.status_code == 200
    assert r.json() == {"status": "generating", "questions": []}
    assert enqueued == [catalog_id]


def test_practice_session_exhausted_at_cap(
    client: TestClient, test_user: tuple, monkeypatch
):
    user, headers = test_user
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    monkeypatch.setattr(
        "app.services.grammar_catalog_service.practice_quiz.MAX_PRACTICE_QUESTIONS_PER_ARTICLE",
        1,
    )
    with Session(engine) as session:
        catalog_id = _seed_article(session, questions=[_mcq(qid="p1")])
        question = session.exec(
            select(GrammarQuestion).where(
                GrammarQuestion.grammar_catalog_id == catalog_id
            )
        ).first()
        assert question is not None and question.id is not None
        record_question_answer(
            session,
            user_id=int(user.id),
            grammar_question_id=int(question.id),
            succeeded=True,
        )

    r = client.post(
        f"/api/v1/grammar-catalog/{catalog_id}/practice-session",
        headers=headers,
    )
    assert r.status_code == 200
    assert r.json()["status"] == "exhausted"
    assert enqueued == []


def test_practice_session_respects_user_timezone_day(
    client: TestClient, test_user: tuple, monkeypatch
):
    user, headers = test_user
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.timezone = "Europe/Brussels"
        session.add(db_user)
        catalog_id = _seed_article(
            session, questions=[_mcq(qid="p-yes"), _mcq(qid="p-no")]
        )
        rows = list(
            session.exec(
                select(GrammarQuestion)
                .where(GrammarQuestion.grammar_catalog_id == catalog_id)
                .order_by(GrammarQuestion.sort_order)
            ).all()
        )
        yesterday_id = int(rows[0].id)
        today_id = int(rows[1].id)
        day_start, _day_end = user_today_utc_range("Europe/Brussels")
        session.add(
            UserGrammarQuestion(
                user_id=int(user.id),
                grammar_question_id=yesterday_id,
                succeeded=True,
                answered_at=day_start - timedelta(seconds=30),
            )
        )
        session.add(
            UserGrammarQuestion(
                user_id=int(user.id),
                grammar_question_id=today_id,
                succeeded=True,
                answered_at=day_start + timedelta(seconds=30),
            )
        )
        session.commit()

    r = client.post(
        f"/api/v1/grammar-catalog/{catalog_id}/practice-session",
        headers=headers,
    )
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ready"
    ids = [q["id"] for q in body["questions"]]
    assert ids == [yesterday_id]


def test_generate_and_append_uses_practice_prompt(client: TestClient, monkeypatch):
    client.get("/health")
    seen: dict = {}

    def fake_gemini(**kwargs):
        seen["prompt"] = kwargs["prompt"]
        return (
            {
                "weight": "standard",
                "questions": [_mcq(qid="fresh-1"), _mcq(qid="p-old")],
            },
            {"total_tokens": 1, "cost_usd": 0},
        )

    monkeypatch.setattr(
        "app.services.grammar_catalog_service.practice_quiz.call_gemini_api",
        fake_gemini,
    )
    monkeypatch.setattr(
        "app.services.grammar_catalog_service.practice_quiz.get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )
    with Session(engine) as session:
        catalog_id = _seed_article(
            session,
            questions=[_mcq(qid="t1", kind="theory"), _mcq(qid="p-old")],
        )

    inserted = generate_and_append_practice_questions(catalog_id)
    assert inserted == 1
    prompt = seen["prompt"]
    assert "Write 10 new practice-only questions" in prompt
    assert "p-old" in prompt
    assert "t1" in prompt
    with Session(engine) as session:
        slugs = session.exec(
            select(GrammarQuestion.slug).where(
                GrammarQuestion.grammar_catalog_id == catalog_id
            )
        ).all()
        assert "fresh-1" in slugs
        assert slugs.count("p-old") == 1
        assert count_practice_questions(session, catalog_id) == 2


def test_course_practice_session_requires_auth(client: TestClient):
    r = client.post("/api/v1/grammar-catalog/course-practice-session")
    assert r.status_code in (401, 403)


def test_course_practice_session_samples_read_articles_only(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.lang_learning = "it"
        db_user.lang_native = "en"
        session.add(db_user)
        a1 = _seed_article(
            session,
            name="syntax.articles.a1",
            questions=[
                _mcq(qid="a1-theory", kind="theory"),
                _mcq(qid="a1-p1"),
                _mcq(qid="a1-p2"),
            ],
        )
        a2 = _seed_article(
            session,
            name="syntax.articles.a2",
            cefr="A2",
            step=2,
            questions=[_mcq(qid="a2-p1")],
        )
        unread = _seed_article(
            session,
            name="syntax.articles.unread",
            cefr="A2",
            step=3,
            questions=[_mcq(qid="unread-p")],
        )
        set_article_read(session, user_id=int(user.id), grammar_catalog_id=a1, is_read=True)
        set_article_read(session, user_id=int(user.id), grammar_catalog_id=a2, is_read=True)
        a1_practice = session.exec(
            select(GrammarQuestion).where(
                GrammarQuestion.grammar_catalog_id == a1,
                GrammarQuestion.kind == "practice",
            )
        ).all()
        done_id = int(a1_practice[0].id)
        record_question_answer(
            session,
            user_id=int(user.id),
            grammar_question_id=done_id,
            succeeded=True,
        )
        unread_id = session.exec(
            select(GrammarQuestion.id).where(
                GrammarQuestion.grammar_catalog_id == unread
            )
        ).first()

    r = client.post(
        "/api/v1/grammar-catalog/course-practice-session",
        headers=headers,
    )
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ready"
    ids = {q["id"] for q in body["questions"]}
    slugs = {q.get("slug") for q in body["questions"]}
    assert done_id not in ids
    assert unread_id not in ids
    assert "unread-p" not in slugs
    assert "a1-theory" not in slugs
    assert all(q.get("kind") == "practice" for q in body["questions"])
    assert all(q.get("article_title") == "Definite articles" for q in body["questions"])
    assert all(isinstance(q.get("grammar_catalog_id"), int) for q in body["questions"])
    assert all(q.get("grammar_catalog_id") > 0 for q in body["questions"])
    assert all(q.get("cefr") in {"A1", "A2"} for q in body["questions"])
    assert any(
        q.get("slug") == "a2-p1" and q.get("cefr") == "A2"
        for q in body["questions"]
    )
    assert slugs <= {"a1-p1", "a1-p2", "a2-p1"}
    assert "a2-p1" in slugs
    assert len(body["questions"]) == 2


def test_course_practice_session_exhausted_without_read_articles(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.lang_learning = "it"
        db_user.lang_native = "en"
        session.add(db_user)
        _seed_article(session, questions=[_mcq(qid="p1")])

    r = client.post(
        "/api/v1/grammar-catalog/course-practice-session",
        headers=headers,
    )
    assert r.status_code == 200
    assert r.json() == {"status": "exhausted", "questions": []}


def test_course_practice_session_restricts_to_requested_read_ids(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.lang_learning = "it"
        db_user.lang_native = "en"
        session.add(db_user)
        a1 = _seed_article(
            session,
            name="syntax.articles.a1",
            questions=[_mcq(qid="a1-p1"), _mcq(qid="a1-p2")],
        )
        a2 = _seed_article(
            session,
            name="syntax.articles.a2",
            cefr="A2",
            step=2,
            questions=[_mcq(qid="a2-p1")],
        )
        unread = _seed_article(
            session,
            name="syntax.articles.unread",
            cefr="A2",
            step=3,
            questions=[_mcq(qid="unread-p")],
        )
        set_article_read(session, user_id=int(user.id), grammar_catalog_id=a1, is_read=True)
        set_article_read(session, user_id=int(user.id), grammar_catalog_id=a2, is_read=True)

    r = client.post(
        "/api/v1/grammar-catalog/course-practice-session",
        headers=headers,
        json={"grammar_catalog_ids": [a2, unread]},
    )
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ready"
    slugs = {q.get("slug") for q in body["questions"]}
    assert slugs == {"a2-p1"}
    assert all(q.get("grammar_catalog_id") == a2 for q in body["questions"])


def test_course_practice_session_exhausted_when_requested_ids_unread(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.lang_learning = "it"
        db_user.lang_native = "en"
        session.add(db_user)
        read_id = _seed_article(
            session,
            name="syntax.articles.read",
            questions=[_mcq(qid="read-p")],
        )
        unread_id = _seed_article(
            session,
            name="syntax.articles.unread",
            cefr="A2",
            step=2,
            questions=[_mcq(qid="unread-p")],
        )
        set_article_read(
            session, user_id=int(user.id), grammar_catalog_id=read_id, is_read=True
        )

    r = client.post(
        "/api/v1/grammar-catalog/course-practice-session",
        headers=headers,
        json={"grammar_catalog_ids": [unread_id]},
    )
    assert r.status_code == 200
    assert r.json() == {"status": "exhausted", "questions": []}


def _mark_pair(session: Session, user: User) -> None:
    db_user = session.get(User, user.id)
    assert db_user is not None
    db_user.lang_learning = "it"
    db_user.lang_native = "en"
    session.add(db_user)


def _answer_all_practice(
    session: Session, *, user_id: int, catalog_ids: list[int]
) -> None:
    rows = session.exec(
        select(GrammarQuestion).where(
            GrammarQuestion.grammar_catalog_id.in_(catalog_ids),
            GrammarQuestion.kind == "practice",
        )
    ).all()
    for row in rows:
        assert row.id is not None
        record_question_answer(
            session,
            user_id=user_id,
            grammar_question_id=int(row.id),
            succeeded=True,
        )


def test_course_practice_session_generating_when_no_unused_questions(
    client: TestClient, test_user: tuple, monkeypatch
):
    user, headers = test_user
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    with Session(engine) as session:
        _mark_pair(session, user)
        catalog_id = _seed_article(session, questions=[_mcq(qid="p1")])
        set_article_read(
            session, user_id=int(user.id), grammar_catalog_id=catalog_id, is_read=True
        )
        _answer_all_practice(
            session, user_id=int(user.id), catalog_ids=[catalog_id]
        )

    r = client.post(
        "/api/v1/grammar-catalog/course-practice-session",
        headers=headers,
    )
    assert r.status_code == 200
    assert r.json() == {"status": "generating", "questions": []}
    assert enqueued == [catalog_id]


def test_course_practice_session_generating_picks_from_filter(
    client: TestClient, test_user: tuple, monkeypatch
):
    user, headers = test_user
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    with Session(engine) as session:
        _mark_pair(session, user)
        a1 = _seed_article(
            session, name="syntax.articles.a1", questions=[_mcq(qid="a1-p")]
        )
        a2 = _seed_article(
            session,
            name="syntax.articles.a2",
            cefr="A2",
            step=2,
            questions=[_mcq(qid="a2-p")],
        )
        unread = _seed_article(
            session,
            name="syntax.articles.unread",
            cefr="A2",
            step=3,
            questions=[_mcq(qid="unread-p")],
        )
        set_article_read(session, user_id=int(user.id), grammar_catalog_id=a1, is_read=True)
        set_article_read(session, user_id=int(user.id), grammar_catalog_id=a2, is_read=True)
        _answer_all_practice(
            session, user_id=int(user.id), catalog_ids=[a1, a2, unread]
        )

    r = client.post(
        "/api/v1/grammar-catalog/course-practice-session",
        headers=headers,
        json={"grammar_catalog_ids": [a2, unread]},
    )
    assert r.status_code == 200
    assert r.json() == {"status": "generating", "questions": []}
    assert enqueued == [a2]


def test_course_practice_session_exhausted_when_filtered_at_cap(
    client: TestClient, test_user: tuple, monkeypatch
):
    user, headers = test_user
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    monkeypatch.setattr(
        "app.services.grammar_catalog_service.practice_quiz.MAX_PRACTICE_QUESTIONS_PER_ARTICLE",
        1,
    )
    with Session(engine) as session:
        _mark_pair(session, user)
        catalog_id = _seed_article(session, questions=[_mcq(qid="p1")])
        set_article_read(
            session, user_id=int(user.id), grammar_catalog_id=catalog_id, is_read=True
        )
        _answer_all_practice(
            session, user_id=int(user.id), catalog_ids=[catalog_id]
        )

    r = client.post(
        "/api/v1/grammar-catalog/course-practice-session",
        headers=headers,
    )
    assert r.status_code == 200
    assert r.json() == {"status": "exhausted", "questions": []}
    assert enqueued == []


def test_course_practice_session_skips_capped_article_when_generating(
    client: TestClient, test_user: tuple, monkeypatch
):
    user, headers = test_user
    enqueued: list[int] = []
    _patch_enqueue(monkeypatch, enqueued)
    monkeypatch.setattr(
        "app.services.grammar_catalog_service.practice_quiz.MAX_PRACTICE_QUESTIONS_PER_ARTICLE",
        1,
    )
    with Session(engine) as session:
        _mark_pair(session, user)
        capped = _seed_article(
            session, name="syntax.articles.capped", questions=[_mcq(qid="capped-p")]
        )
        open_id = _seed_article(
            session,
            name="syntax.articles.open",
            cefr="A2",
            step=2,
        )
        set_article_read(
            session, user_id=int(user.id), grammar_catalog_id=capped, is_read=True
        )
        set_article_read(
            session, user_id=int(user.id), grammar_catalog_id=open_id, is_read=True
        )
        _answer_all_practice(session, user_id=int(user.id), catalog_ids=[capped])

    r = client.post(
        "/api/v1/grammar-catalog/course-practice-session",
        headers=headers,
    )
    assert r.status_code == 200
    assert r.json() == {"status": "generating", "questions": []}
    assert enqueued == [open_id]


def test_course_practice_session_randomly_picks_filtered_article(
    client: TestClient, test_user: tuple
):
    user, _headers = test_user
    with Session(engine) as session:
        _mark_pair(session, user)
        a1 = _seed_article(
            session, name="syntax.articles.a1", questions=[_mcq(qid="a1-p")]
        )
        a2 = _seed_article(
            session,
            name="syntax.articles.a2",
            cefr="A2",
            step=2,
            questions=[_mcq(qid="a2-p")],
        )
        set_article_read(session, user_id=int(user.id), grammar_catalog_id=a1, is_read=True)
        set_article_read(session, user_id=int(user.id), grammar_catalog_id=a2, is_read=True)
        _answer_all_practice(session, user_id=int(user.id), catalog_ids=[a1, a2])
        result = start_course_practice_session(
            session,
            user_id=int(user.id),
            learning_language_code="it",
            native_language_code="en",
            timezone_str=None,
            rng=random.Random(0),
        )
        assert result.status == "generating"
        assert result.should_generate is True
        assert result.generate_catalog_id in {a1, a2}
        other = start_course_practice_session(
            session,
            user_id=int(user.id),
            learning_language_code="it",
            native_language_code="en",
            timezone_str=None,
            grammar_catalog_ids=[a2],
            rng=random.Random(0),
        )
        assert other.generate_catalog_id == a2

