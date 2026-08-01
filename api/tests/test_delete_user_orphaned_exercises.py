"""User deletion must succeed when exercises outlive deleted lemma progress."""
import uuid
from datetime import datetime, timedelta

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Exercise, Lesson, User, UserLemmaScript
from app.services.concept_service import delete_concept_and_associated_resources
from app.services.user_service import (
    delete_all_user_data_keep_account,
    delete_user_account,
    delete_user_data,
)
from conftest import _create_user
from tests.lessons.helpers import _create_concept_unit, _ensure_learning_language_and_script


def _seed_orphaned_exercise(session: Session, user_id: int, term: str) -> int:
    """Create a lesson exercise, then delete the concept so ULS is gone but exercise remains."""
    _ensure_learning_language_and_script(session, user_id)
    concept_id, lemma_id = _create_concept_unit(
        session, user_id, term, with_user_lemma_script=True
    )
    uls = session.exec(
        select(UserLemmaScript).where(
            UserLemmaScript.user_id == user_id,
            UserLemmaScript.lemma_id == lemma_id,
        )
    ).first()
    assert uls is not None and uls.id is not None

    now = datetime.utcnow()
    lesson = Lesson(
        user_id=user_id,
        learning_language="en",
        kind="new",
        start_time=now - timedelta(minutes=5),
        end_time=now,
    )
    session.add(lesson)
    session.commit()
    session.refresh(lesson)

    session.add(
        Exercise(
            user_lemma_script_id=uls.id,
            lesson_id=lesson.id,
            exercise_type="Discovery",
            result="success",
            start_time=now - timedelta(minutes=4),
            end_time=now - timedelta(minutes=3),
        )
    )
    session.commit()

    delete_concept_and_associated_resources(session, concept_id)

    orphan = session.exec(
        select(Exercise).where(Exercise.lesson_id == lesson.id)
    ).first()
    assert orphan is not None
    assert orphan.user_lemma_script_id is None
    assert lesson.id is not None
    return lesson.id


def test_delete_user_data_succeeds_with_orphaned_exercises(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(
            session, f"orph_data_{suffix}", f"orph_data_{suffix}@example.com"
        )
        user_id = user.id
        lesson_id = _seed_orphaned_exercise(session, user_id, f"term_data_{suffix}")

    with Session(engine) as session:
        result = delete_user_data(session, user_id)
        assert result["lessons_deleted"] >= 1

    with Session(engine) as session:
        assert session.get(Lesson, lesson_id) is None
        assert (
            session.exec(select(Exercise).where(Exercise.lesson_id == lesson_id)).first()
            is None
        )


def test_delete_user_account_succeeds_with_orphaned_exercises(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(
            session, f"orph_acct_{suffix}", f"orph_acct_{suffix}@example.com"
        )
        user_id = user.id
        _seed_orphaned_exercise(session, user_id, f"term_acct_{suffix}")

    with Session(engine) as session:
        delete_user_account(session, user_id)

    with Session(engine) as session:
        assert session.get(User, user_id) is None


def test_delete_all_user_data_succeeds_with_orphaned_exercises(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(
            session, f"orph_all_{suffix}", f"orph_all_{suffix}@example.com"
        )
        user_id = user.id
        lesson_id = _seed_orphaned_exercise(session, user_id, f"term_all_{suffix}")

    with Session(engine) as session:
        delete_all_user_data_keep_account(session, user_id)

    with Session(engine) as session:
        assert session.get(User, user_id) is not None
        assert session.get(Lesson, lesson_id) is None
