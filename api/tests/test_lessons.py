"""Lessons endpoints: recompute-srs, generate (auth)."""
from fastapi.testclient import TestClient
from sqlmodel import Session, select
from datetime import datetime, timedelta

from app.core.database import engine
from app.models.models import (
    Concept,
    Exercise,
    Language,
    Lemma,
    LemmaScript,
    LanguageScript,
    Script,
    User,
    UserLemmaScript,
    Lesson,
)

FILTER_CONFIG = {
    "user_id": None,
    "visible_languages": "en",
    "topic_ids": None,
    "include_without_topic": True,
    "has_images": None,
    "has_audio": None,
    "is_complete": None,
    "search": None,
    "leitner_bins": None,
    "learning_status": None,
    "only_own_concepts": None,
}


def test_recompute_srs_requires_auth(client: TestClient):
    """POST /api/v1/lessons/recompute-srs without token returns 401 or 403."""
    response = client.post("/api/v1/lessons/recompute-srs")
    assert response.status_code in (401, 403)


def test_recompute_srs_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """POST /api/v1/lessons/recompute-srs with auth returns 200."""
    response = client.post(
        "/api/v1/lessons/recompute-srs",
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "updated_count" in data or "message" in data or "detail" in data or data == {}


def test_lesson_generate_requires_auth(client: TestClient):
    """POST /api/v1/lessons/generate without token returns 401 or 403."""
    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": FILTER_CONFIG,
            "language": "en",
            "native_language": None,
            "max_n": 5,
            "include_with_user_lemma": False,
            "include_without_user_lemma": True,
        },
    )
    assert response.status_code in (401, 403)


def test_lesson_generate_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """POST /api/v1/lessons/generate with auth returns 200 and concepts list."""
    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": FILTER_CONFIG,
            "language": "en",
            "native_language": None,
            "max_n": 5,
            "include_with_user_lemma": False,
            "include_without_user_lemma": True,
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "concepts" in data or "concept_ids" in data or isinstance(data, list)


def test_complete_lesson_requires_script_id_field(client: TestClient, auth_headers: dict, test_user):
    """POST /api/v1/lessons/complete requires script_id in each exercise."""
    user, _ = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        db_user.lang_learning = "en"
        session.add(db_user)
        session.commit()

    response = client.post(
        "/api/v1/lessons/complete",
        json={
            "user_id": user.id,
            "kind": "new",
            "exercises": [
                {
                    "lemma_id": 1,
                    "exercise_type": "match_info_image",
                    "result": "success",
                    "start_time": "2026-01-01T10:00:00Z",
                    "end_time": "2026-01-01T10:00:10Z",
                }
            ],
            "user_lemmas": [],
        },
        headers=auth_headers,
    )
    assert response.status_code == 422


def test_complete_lesson_writes_user_lemma_script_exercise_link(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    """Lesson completion writes script-level progress and exercise linkage."""
    user, _ = test_user
    lemma_id = None
    with Session(engine) as session:
        if session.get(Language, "en") is None:
            session.add(Language(code="en", name="English"))
            session.commit()
        if session.get(Script, 1) is None:
            session.add(Script(id=1, code="latin", name="Latin", type="alphabet"))
            session.commit()
        if session.get(LanguageScript, ("en", 1)) is None:
            session.add(
                LanguageScript(
                    language_code="en",
                    script_id=1,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.commit()

        db_user = session.get(User, user.id)
        db_user.lang_learning = "en"
        session.add(db_user)
        session.commit()

        concept = Concept(user_id=user.id, term="Hello")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            term="Hello",
            description="Greeting",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        lemma_id = lemma.id

        if session.exec(
            select(LemmaScript).where(
                LemmaScript.lemma_id == lemma.id,
                LemmaScript.script_id == 1,
            )
        ).first() is None:
            session.add(LemmaScript(lemma_id=lemma.id, script_id=1, text="Hello"))
            session.commit()

    assert lemma_id is not None

    response = client.post(
        "/api/v1/lessons/complete",
        json={
            "user_id": user.id,
            "kind": "new",
            "exercises": [
                {
                        "lemma_id": lemma_id,
                    "script_id": 1,
                    "exercise_type": "match_info_image",
                    "result": "success",
                    "start_time": "2026-01-01T10:00:00Z",
                    "end_time": "2026-01-01T10:00:10Z",
                }
            ],
            "user_lemmas": [],
        },
        headers=auth_headers,
    )
    assert response.status_code == 200

    with Session(engine) as session:
        uls = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        assert uls is not None

        exercise = session.exec(
            select(Exercise).where(Exercise.user_lemma_script_id == uls.id)
        ).first()
        assert exercise is not None
        assert exercise.user_lemma_id is None


def _ensure_learning_language_and_script(session: Session, user_id: int) -> None:
    if session.get(Language, "en") is None:
        session.add(Language(code="en", name="English"))
        session.commit()
    if session.get(Script, 1) is None:
        session.add(Script(id=1, code="latin", name="Latin", type="alphabet"))
        session.commit()
    if session.get(LanguageScript, ("en", 1)) is None:
        session.add(
            LanguageScript(
                language_code="en",
                script_id=1,
                is_default=True,
                learning_order=1,
            )
        )
        session.commit()
    db_user = session.get(User, user_id)
    db_user.lang_learning = "en"
    db_user.lang_native = "en"
    session.add(db_user)
    session.commit()


def _create_concept_unit(
    session: Session,
    user_id: int,
    term: str,
    with_user_lemma_script: bool,
    next_review_at: datetime | None = None,
    leitner_bin: int = 1,
) -> tuple[int, int]:
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.commit()
    session.refresh(concept)

    lemma = Lemma(
        concept_id=concept.id,
        language_code="en",
        term=term,
        description=f"{term} description",
        status="active",
        source="test",
    )
    session.add(lemma)
    session.commit()
    session.refresh(lemma)

    lemma_script = LemmaScript(lemma_id=lemma.id, script_id=1, text=term)
    session.add(lemma_script)
    session.commit()

    if with_user_lemma_script:
        session.add(
            UserLemmaScript(
                user_id=user_id,
                lemma_id=lemma.id,
                script_id=1,
                leitner_bin=leitner_bin,
                next_review_at=next_review_at,
            )
        )
        session.commit()
    assert concept.id is not None
    assert lemma.id is not None
    return concept.id, lemma.id


def test_lesson_generate_auto_prioritizes_review_cards(client: TestClient, auth_headers: dict, test_user):
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _create_concept_unit(
            session,
            user.id,
            term="DueCard",
            with_user_lemma_script=True,
            next_review_at=now - timedelta(hours=1),
            leitner_bin=3,
        )
        _create_concept_unit(
            session,
            user.id,
            term="NewCard",
            with_user_lemma_script=False,
        )
        _create_concept_unit(
            session,
            user.id,
            term="PracticeCard",
            with_user_lemma_script=True,
            next_review_at=now + timedelta(hours=12),
            leitner_bin=2,
        )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 10,
            "card_mode": "auto",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["effective_card_mode"] == "learned"
    assert (data.get("due_cards_count") or 0) > 0
    concept_ids = {c["concept_id"] for c in data.get("concepts", [])}
    assert len(concept_ids) >= 1


def test_lesson_generate_auto_falls_back_to_new_before_practice(client: TestClient, auth_headers: dict, test_user):
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _create_concept_unit(
            session,
            user.id,
            term="OnlyNewCard",
            with_user_lemma_script=False,
        )
        _create_concept_unit(
            session,
            user.id,
            term="OnlyPracticeCard",
            with_user_lemma_script=True,
            next_review_at=now + timedelta(hours=8),
            leitner_bin=2,
        )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 10,
            "card_mode": "auto",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["effective_card_mode"] == "new"
    concepts = data.get("concepts", [])
    assert len(concepts) >= 1
    for concept in concepts:
        assert concept["learning_lemma"]["translation"] == "OnlyNewCard"


def test_lesson_generate_auto_falls_back_to_practice_with_requested_size(
    client: TestClient, auth_headers: dict, test_user
):
    user, _ = test_user
    now = datetime.utcnow()
    filter_config = {**FILTER_CONFIG, "only_own_concepts": True}

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        for idx in range(12):
            _create_concept_unit(
                session,
                user.id,
                term=f"PracticeOnly{idx}",
                with_user_lemma_script=True,
                next_review_at=now + timedelta(hours=6 + idx),
                leitner_bin=2,
            )

    response = client.post(
        "/api/v1/lessons/generate",
        json={
            "filter_config": filter_config,
            "language": "en",
            "native_language": "en",
            "max_n": 10,
            "card_mode": "auto",
        },
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["effective_card_mode"] == "learned"
    assert data.get("due_cards_count", 0) == 0
    assert len(data.get("concepts", [])) == 10


def test_complete_lesson_learned_not_due_does_not_mutate_srs(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    user, _ = test_user
    now = datetime.utcnow()
    frozen_next_review = now + timedelta(hours=10)

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _, lemma_id = _create_concept_unit(
            session,
            user.id,
            term="SafePracticeCard",
            with_user_lemma_script=True,
            next_review_at=frozen_next_review,
            leitner_bin=4,
        )
        uls_before = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        assert uls_before is not None
        old_bin = uls_before.leitner_bin
        old_next_review_at = uls_before.next_review_at
        old_last_review = uls_before.last_review_time

    response = client.post(
        "/api/v1/lessons/complete",
        json={
            "user_id": user.id,
            "kind": "learned",
            "exercises": [
                {
                    "lemma_id": lemma_id,
                    "script_id": 1,
                    "exercise_type": "match_info_image",
                    "result": "success",
                    "start_time": now.isoformat() + "Z",
                    "end_time": (now + timedelta(seconds=10)).isoformat() + "Z",
                }
            ],
            "user_lemmas": [],
        },
        headers=auth_headers,
    )
    assert response.status_code == 200

    with Session(engine) as session:
        uls_after = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        assert uls_after is not None
        assert uls_after.leitner_bin == old_bin
        assert uls_after.next_review_at == old_next_review_at
        assert uls_after.last_review_time == old_last_review

        lesson_rows = session.exec(
            select(Lesson).where(Lesson.user_id == user.id)
        ).all()
        assert len(lesson_rows) >= 1
