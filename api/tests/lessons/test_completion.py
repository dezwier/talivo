"""Lesson completion (split from test_lessons.py)."""
import json
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select
from datetime import datetime, timedelta

from app.core.database import engine
from app.models.models import (
    Concept,
    ConceptTopic,
    Exercise,
    GrammarBreakdown,
    Language,
    Lemma,
    LemmaScript,
    LanguageScript,
    Script,
    Topic,
    User,
    UserLemmaScript,
    Lesson,
    UserTopic,
)
from app.models.enums import TopicShareStatus, TopicVisibility

from tests.lessons.conftest import FILTER_CONFIG
from tests.lessons.helpers import (
    _create_concept_unit,
    _ensure_learning_language_and_script,
)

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
    script_id: int = 1,
) -> tuple[int, int]:
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.commit()
    session.refresh(concept)

    lemma = Lemma(
        concept_id=concept.id,
        language_code="en",
        description=f"{term} description",
        status="active",
        source="test",
    )
    session.add(lemma)
    session.commit()
    session.refresh(lemma)

    lemma_script = LemmaScript(lemma_id=lemma.id, script_id=script_id, text=term)
    session.add(lemma_script)
    session.commit()

    if with_user_lemma_script:
        session.add(
            UserLemmaScript(
                user_id=user_id,
                lemma_id=lemma.id,
                script_id=script_id,
                leitner_bin=leitner_bin,
                next_review_at=next_review_at,
            )
        )
        session.commit()
    assert concept.id is not None
    assert lemma.id is not None
    return concept.id, lemma.id


def _ensure_script_for_language(
    session: Session,
    *,
    language_code: str,
    script_id: int,
    script_code: str,
    script_name: str,
    learning_order: int,
    is_default: bool = False,
) -> None:
    if session.get(Language, language_code) is None:
        session.add(Language(code=language_code, name=language_code.upper()))
        session.commit()

    if session.get(Script, script_id) is None:
        session.add(Script(id=script_id, code=script_code, name=script_name, type="alphabet"))
        session.commit()

    language_script = session.get(LanguageScript, (language_code, script_id))
    if language_script is None:
        session.add(
            LanguageScript(
                language_code=language_code,
                script_id=script_id,
                is_default=is_default,
                learning_order=learning_order,
            )
        )
    else:
        language_script.learning_order = learning_order
        language_script.is_default = is_default
        session.add(language_script)
    session.commit()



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


def test_complete_lesson_rolls_back_when_srs_update_fails(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    """Lesson + exercises must not persist if SRS update fails mid-completion.

    Regression for dual-commit: previously exercises were committed before SRS,
    so an SRS failure left orphan lesson history without progress updates.
    """
    from unittest.mock import patch

    user, _ = test_user
    now = datetime.utcnow()

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _, lemma_id = _create_concept_unit(
            session,
            user.id,
            term=f"AtomicLesson_{uuid.uuid4().hex[:6]}",
            with_user_lemma_script=False,
        )
        lessons_before = len(
            session.exec(select(Lesson).where(Lesson.user_id == user.id)).all()
        )

    with patch(
        "app.services.lesson_completion_service.update_srs_for_lesson_script",
        side_effect=RuntimeError("simulated SRS failure"),
    ):
        response = client.post(
            "/api/v1/lessons/complete",
            headers=auth_headers,
            json={
                "user_id": user.id,
                "kind": "new",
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
        )

    assert response.status_code == 400
    assert "Failed to complete lesson" in response.json()["detail"]

    with Session(engine) as session:
        lessons_after = session.exec(
            select(Lesson).where(Lesson.user_id == user.id)
        ).all()
        uls = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        exercises = session.exec(
            select(Exercise).where(
                Exercise.lesson_id.in_(
                    select(Lesson.id).where(Lesson.user_id == user.id)
                )
            )
        ).all()

        assert len(lessons_after) == lessons_before
        assert uls is None
        assert exercises == []

