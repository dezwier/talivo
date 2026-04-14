"""Lessons endpoints: recompute-srs, generate (auth)."""
from fastapi.testclient import TestClient
from sqlmodel import Session, select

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
