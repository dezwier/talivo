"""Lesson completion (split from test_lessons.py)."""

from datetime import datetime, timedelta

from factories import ensure_lang, learn_in
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    Concept,
    Exercise,
    LanguageScript,
    Lemma,
    LemmaScript,
    Lesson,
    Script,
    User,
    UserLemmaScript,
)
from tests.lessons.helpers import _create_concept_unit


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
        ensure_lang(session, "en", "English")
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


def test_complete_lesson_learned_not_due_does_not_mutate_srs(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    user, _ = test_user
    now = datetime.utcnow()
    frozen_next_review = now + timedelta(hours=10)

    with Session(engine) as session:
        learn_in(session, user.id)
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




def _lesson_body(user_id: int, lemma_ids: list[int], client_lesson_id: str | None = None) -> dict:
    body: dict = {
        "user_id": user_id,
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
            for lemma_id in lemma_ids
        ],
        "user_lemmas": [],
    }
    if client_lesson_id is not None:
        body["client_lesson_id"] = client_lesson_id
    return body


def _learning_english(user_id: int) -> None:
    with Session(engine) as session:
        ensure_lang(session, "en", "English")
        if session.get(Script, 1) is None:
            session.add(Script(id=1, code="latin", name="Latin", type="alphabet"))
            session.commit()
        db_user = session.get(User, user_id)
        db_user.lang_learning = "en"
        session.add(db_user)
        session.commit()


def test_complete_lesson_sent_twice_is_recorded_once(client: TestClient, auth_headers: dict, test_user):
    """The app sends a lesson again when no answer came: same client_lesson_id, one lesson."""
    user, _ = test_user
    _learning_english(user.id)
    with Session(engine) as session:
        _, lemma_id = _create_concept_unit(session, user.id, "retry", with_user_lemma_script=False)

    body = _lesson_body(user.id, [lemma_id], client_lesson_id="lesson-abc")
    first = client.post("/api/v1/lessons/complete", json=body, headers=auth_headers)
    again = client.post("/api/v1/lessons/complete", json=body, headers=auth_headers)
    assert first.status_code == 200
    assert again.status_code == 200
    assert again.json()["created_exercises_count"] == 1

    with Session(engine) as session:
        lessons = session.exec(select(Lesson).where(Lesson.user_id == user.id)).all()
        assert [lesson.client_id for lesson in lessons] == ["lesson-abc"]
        assert len(session.exec(select(Exercise).where(Exercise.lesson_id == lessons[0].id)).all()) == 1


def test_complete_lesson_leaves_out_deleted_cards(client: TestClient, auth_headers: dict, test_user):
    """A card deleted after the lesson was made does not lose the rest of the lesson."""
    user, _ = test_user
    _learning_english(user.id)
    with Session(engine) as session:
        _, lemma_id = _create_concept_unit(session, user.id, "kept", with_user_lemma_script=False)

    response = client.post(
        "/api/v1/lessons/complete",
        json=_lesson_body(user.id, [lemma_id, 987654321]),
        headers=auth_headers,
    )
    assert response.status_code == 200
    assert response.json()["created_exercises_count"] == 1

    only_deleted = client.post(
        "/api/v1/lessons/complete",
        json=_lesson_body(user.id, [987654321]),
        headers=auth_headers,
    )
    assert only_deleted.status_code == 200
    assert only_deleted.json()["created_exercises_count"] == 0


def test_lesson_is_recorded_in_the_language_of_its_cards(client: TestClient, auth_headers: dict, test_user):
    """A lesson sent after the user switched language keeps the language it was done in."""
    user, _ = test_user
    _learning_english(user.id)
    with Session(engine) as session:
        _, lemma_id = _create_concept_unit(session, user.id, "late", with_user_lemma_script=False)
        ensure_lang(session, "nl", "Dutch")
        db_user = session.get(User, user.id)
        db_user.lang_learning = "nl"
        session.add(db_user)
        session.commit()

    response = client.post(
        "/api/v1/lessons/complete", json=_lesson_body(user.id, [lemma_id]), headers=auth_headers
    )
    assert response.status_code == 200
    with Session(engine) as session:
        assert [lesson.learning_language for lesson in session.exec(select(Lesson)).all()] == ["en"]


def test_a_passing_database_error_is_not_a_refused_lesson():
    """A dropped connection or a deadlock goes up as it is (a 500: the app sends the lesson
    again); only what is wrong with the lesson itself becomes a 400, which the app drops."""
    from sqlalchemy.exc import IntegrityError, OperationalError

    from app.services.lesson_service.completion import _is_passing_db_error

    assert _is_passing_db_error(OperationalError("commit", {}, Exception("deadlock detected")))
    assert not _is_passing_db_error(IntegrityError("insert", {}, Exception("unique")))
    assert not _is_passing_db_error(ValueError("bad lesson"))
