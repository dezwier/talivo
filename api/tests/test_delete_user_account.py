"""Account deletion keeps shared concepts and clears audit FKs."""
import uuid
from datetime import datetime, timedelta

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    Concept,
    ContentReport,
    Exercise,
    Lemma,
    Lesson,
    User,
    UserLemmaScript,
)
from app.services.concept_service import delete_concept_and_associated_resources
from app.services.user_service import (
    delete_all_user_data_keep_account,
    delete_user_account,
    delete_user_data,
)
from conftest import _create_user
from tests.lessons.helpers import _create_concept_unit, _ensure_learning_language_and_script


def test_delete_user_account_keeps_concepts_and_clears_user_fks(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"del_owner_{suffix}", f"del_owner_{suffix}@example.com"
        )
        other = _create_user(
            session, f"del_other_{suffix}", f"del_other_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, owner.id)
        _ensure_learning_language_and_script(session, other.id)
        concept_id, lemma_id = _create_concept_unit(
            session, owner.id, f"shared_{suffix}", with_user_lemma_script=True
        )
        session.add(
            UserLemmaScript(
                user_id=other.id,
                lemma_id=lemma_id,
                script_id=1,
                leitner_bin=1,
            )
        )
        concept = session.get(Concept, concept_id)
        assert concept is not None
        concept.updated_by_user_id = owner.id
        lemma = session.get(Lemma, lemma_id)
        assert lemma is not None
        lemma.updated_by_user_id = owner.id
        session.add(concept)
        session.add(lemma)
        session.commit()
        owner_id = owner.id
        other_id = other.id

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        concept = session.get(Concept, concept_id)
        assert concept is not None
        assert concept.user_id is None
        assert concept.updated_by_user_id is None
        lemma = session.get(Lemma, lemma_id)
        assert lemma is not None
        assert lemma.updated_by_user_id is None
        assert (
            session.exec(
                select(UserLemmaScript).where(UserLemmaScript.user_id == other_id)
            ).first()
            is not None
        )


def test_delete_user_account_removes_content_reports_owned_by_user(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"del_cr_{suffix}", f"del_cr_{suffix}@example.com"
        )
        reporter = _create_user(
            session, f"del_rep_{suffix}", f"del_rep_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, owner.id)
        concept_id, _ = _create_concept_unit(
            session, owner.id, f"reported_{suffix}", with_user_lemma_script=False
        )
        session.add(
            ContentReport(
                concept_id=concept_id,
                reported_by_user_id=reporter.id,
                owned_by_user_id=owner.id,
                reason_code="spam",
                report_target_type="card",
            )
        )
        session.commit()
        owner_id = owner.id
        report = session.exec(
            select(ContentReport).where(ContentReport.owned_by_user_id == owner_id)
        ).first()
        assert report is not None
        report_id = report.id

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        assert session.get(ContentReport, report_id) is None
        assert session.get(Concept, concept_id) is not None


def test_delete_account_endpoint_succeeds_with_concept_audit_refs(
    client: TestClient, test_user
):
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        concept_id, lemma_id = _create_concept_unit(
            session, user.id, f"api_del_{suffix}", with_user_lemma_script=True
        )
        concept = session.get(Concept, concept_id)
        assert concept is not None
        concept.updated_by_user_id = user.id
        lemma = session.get(Lemma, lemma_id)
        assert lemma is not None
        lemma.updated_by_user_id = user.id
        session.add(concept)
        session.add(lemma)
        session.commit()

    response = client.delete("/api/v1/auth/account", headers=headers)
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(User, user.id) is None
        concept = session.get(Concept, concept_id)
        assert concept is not None
        assert concept.user_id is None
        assert concept.updated_by_user_id is None


def _studied_card_then_delete_concept(session: Session, user_id: int, term: str) -> int:
    """Practice a card, delete it, and return the exercise left on the lesson.

    Concept deletion nulls ``user_lemma_script_id`` and removes the progress
    row, but the exercise and lesson remain.
    """
    now = datetime.utcnow()
    _ensure_learning_language_and_script(session, user_id)
    concept_id, lemma_id = _create_concept_unit(
        session, user_id, term, with_user_lemma_script=True
    )
    progress = session.exec(
        select(UserLemmaScript).where(
            UserLemmaScript.user_id == user_id,
            UserLemmaScript.lemma_id == lemma_id,
        )
    ).one()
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
    exercise = Exercise(
        user_lemma_script_id=progress.id,
        lesson_id=lesson.id,
        exercise_type="Discovery",
        result="success",
        start_time=now - timedelta(minutes=4),
        end_time=now,
    )
    session.add(exercise)
    session.commit()
    session.refresh(exercise)
    exercise_id = exercise.id
    lesson_id = lesson.id

    delete_concept_and_associated_resources(session, concept_id)

    orphan = session.get(Exercise, exercise_id)
    assert orphan is not None
    assert orphan.user_lemma_script_id is None
    assert orphan.lesson_id == lesson_id
    assert session.get(Lesson, lesson_id) is not None
    assert session.get(Concept, concept_id) is None
    return exercise_id


def test_delete_user_account_removes_exercises_orphaned_by_concept_delete(
    client: TestClient,
):
    """Studying a card and then deleting it must not block account deletion."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"orphan_owner_{suffix}", f"orphan_owner_{suffix}@example.com"
        )
        other = _create_user(
            session, f"orphan_other_{suffix}", f"orphan_other_{suffix}@example.com"
        )
        owner_id = owner.id
        other_id = other.id
        orphan_id = _studied_card_then_delete_concept(
            session, owner_id, f"orphan_{suffix}"
        )
        kept_id = _studied_card_then_delete_concept(
            session, other_id, f"kept_{suffix}"
        )

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        assert session.get(Exercise, orphan_id) is None
        assert session.get(User, other_id) is not None
        assert session.get(Exercise, kept_id) is not None


def test_delete_user_data_removes_exercises_orphaned_by_concept_delete(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"data_owner_{suffix}", f"data_owner_{suffix}@example.com"
        )
        owner_id = owner.id
        orphan_id = _studied_card_then_delete_concept(
            session, owner_id, f"data_{suffix}"
        )

    with Session(engine) as session:
        result = delete_user_data(session, owner_id)

    assert result["exercises_deleted"] == 1
    assert result["lessons_deleted"] == 1
    with Session(engine) as session:
        assert session.get(User, owner_id) is not None
        assert session.get(Exercise, orphan_id) is None
        assert (
            session.exec(select(Lesson).where(Lesson.user_id == owner_id)).first()
            is None
        )


def test_reset_my_data_removes_exercises_orphaned_by_concept_delete(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"reset_owner_{suffix}", f"reset_owner_{suffix}@example.com"
        )
        owner_id = owner.id
        orphan_id = _studied_card_then_delete_concept(
            session, owner_id, f"reset_{suffix}"
        )

    with Session(engine) as session:
        delete_all_user_data_keep_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is not None
        assert session.get(Exercise, orphan_id) is None
        assert (
            session.exec(select(Lesson).where(Lesson.user_id == owner_id)).first()
            is None
        )
