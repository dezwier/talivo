"""Deleting user lemma progress is scoped to one user and one language."""
from __future__ import annotations

from datetime import datetime, timedelta

from conftest import _create_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Exercise, Language, Lemma, Lesson, UserLemmaScript
from tests.lessons.helpers import (
    _create_multilang_concept_unit,
    _ensure_learning_language_and_script,
    _ensure_script_for_language,
)


def _ensure_language(session: Session, code: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=code.upper()))
        session.commit()


def test_delete_language_progress_requires_auth(client):
    response = client.delete("/api/v1/user-lemma-stats/progress/en")
    assert response.status_code in (401, 403)


def test_delete_language_progress_rejects_unknown_language(client, test_user):
    _, headers = test_user
    response = client.delete(
        "/api/v1/user-lemma-stats/progress/zz",
        headers=headers,
    )
    assert response.status_code == 400


def test_delete_language_progress_only_removes_that_user_and_language(
    client, test_user
):
    user, headers = test_user
    now = datetime.utcnow()

    with Session(engine) as session:
        other = _create_user(
            session, f"other_{user.username}", f"other_{user.email}"
        )
        _ensure_learning_language_and_script(session, user.id)
        _ensure_learning_language_and_script(session, other.id)
        _ensure_language(session, "nl")
        _ensure_script_for_language(
            session,
            language_code="nl",
            script_id=1,
            script_code="latin",
            script_name="Latin",
            learning_order=1,
            is_default=True,
        )

        owner_concept_id = _create_multilang_concept_unit(
            session,
            user.id,
            "owner-card",
            {
                "en": {"with_user_lemma_script": True, "leitner_bin": 2},
                "nl": {"with_user_lemma_script": True, "leitner_bin": 3},
            },
        )
        other_concept_id = _create_multilang_concept_unit(
            session,
            other.id,
            "other-card",
            {"en": {"with_user_lemma_script": True, "leitner_bin": 4}},
        )

        owner_en_uls = session.exec(
            select(UserLemmaScript)
            .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
            .where(
                UserLemmaScript.user_id == user.id,
                Lemma.language_code == "en",
            )
        ).one()
        lesson = Lesson(
            user_id=user.id,
            learning_language="en",
            kind="new",
            start_time=now - timedelta(minutes=10),
            end_time=now,
        )
        session.add(lesson)
        session.commit()
        session.refresh(lesson)
        exercise = Exercise(
            user_lemma_script_id=owner_en_uls.id,
            lesson_id=lesson.id,
            exercise_type="Discovery",
            result="success",
            start_time=now - timedelta(minutes=5),
            end_time=now,
        )
        session.add(exercise)
        session.commit()
        session.refresh(exercise)
        exercise_id = exercise.id
        lesson_id = lesson.id

        owner_en_lemma_ids = [
            lemma.id
            for lemma in session.exec(
                select(Lemma).where(
                    Lemma.concept_id == owner_concept_id,
                    Lemma.language_code == "en",
                )
            ).all()
        ]
        other_en_uls_id = session.exec(
            select(UserLemmaScript)
            .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
            .where(
                UserLemmaScript.user_id == other.id,
                Lemma.language_code == "en",
            )
        ).one().id
        owner_nl_uls_id = session.exec(
            select(UserLemmaScript)
            .join(Lemma, Lemma.id == UserLemmaScript.lemma_id)
            .where(
                UserLemmaScript.user_id == user.id,
                Lemma.language_code == "nl",
            )
        ).one().id

    response = client.delete(
        "/api/v1/user-lemma-stats/progress/en",
        headers=headers,
    )
    assert response.status_code == 200
    payload = response.json()
    assert payload["success"] is True
    assert payload["language_code"] == "en"
    assert payload["user_lemma_scripts_deleted"] == 1
    assert payload["exercises_deleted"] == 1

    with Session(engine) as session:
        remaining_owner_ids = [
            row.id
            for row in session.exec(
                select(UserLemmaScript).where(UserLemmaScript.user_id == user.id)
            ).all()
        ]
        assert remaining_owner_ids == [owner_nl_uls_id]
        assert session.get(UserLemmaScript, other_en_uls_id) is not None
        assert session.get(Exercise, exercise_id) is None
        assert session.get(Lesson, lesson_id) is not None
        for lemma_id in owner_en_lemma_ids:
            assert session.get(Lemma, lemma_id) is not None
        assert (
            session.exec(
                select(Lemma).where(Lemma.concept_id == other_concept_id)
            ).first()
            is not None
        )


def test_delete_language_progress_is_idempotent_when_empty(client, test_user):
    _, headers = test_user
    with Session(engine) as session:
        if session.get(Language, "en") is None:
            session.add(Language(code="en", name="English"))
            session.commit()

    response = client.delete(
        "/api/v1/user-lemma-stats/progress/en",
        headers=headers,
    )
    assert response.status_code == 200
    payload = response.json()
    assert payload["user_lemma_scripts_deleted"] == 0
    assert payload["exercises_deleted"] == 0
