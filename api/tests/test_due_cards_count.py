"""Due-card count must match generate_lesson_concepts.due_cards_count."""
from datetime import datetime, timedelta

from sqlmodel import Session

from app.core.database import engine
from app.models.user import User
from app.schemas.filter import FilterConfig
from app.services.lesson_service.generation import generate_lesson_concepts
from app.services.notification_service.due_cards_count import get_due_cards_count, get_due_cards_counts_batch
from tests.lessons.helpers import (
    _create_concept_unit,
    _ensure_learning_language_and_script,
)


def _legacy_due_count(session, user) -> int:
    resp = generate_lesson_concepts(
        session=session,
        user_id=user.id,
        language=user.lang_learning,
        native_language=user.lang_native,
        max_n=1,
        filter_config=FilterConfig(user_id=user.id),
        include_with_user_lemma=True,
        include_without_user_lemma=False,
    )
    return resp.due_cards_count or 0


def test_get_due_cards_count_matches_lesson_generation(test_user):
    user, _ = test_user
    now = datetime.utcnow()
    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _create_concept_unit(
            session,
            user.id,
            term="DueOne",
            with_user_lemma_script=True,
            next_review_at=now - timedelta(hours=1),
            leitner_bin=1,
        )
        _create_concept_unit(
            session,
            user.id,
            term="DueTwo",
            with_user_lemma_script=True,
            next_review_at=now - timedelta(minutes=5),
            leitner_bin=2,
        )
        _create_concept_unit(
            session,
            user.id,
            term="NotDue",
            with_user_lemma_script=True,
            next_review_at=now + timedelta(days=1),
            leitner_bin=1,
        )
        _create_concept_unit(
            session,
            user.id,
            term="NewCard",
            with_user_lemma_script=False,
        )
        db_user = session.get(User, user.id)
        expected = _legacy_due_count(session, db_user)
        actual = get_due_cards_count(session, user.id)
        batched = get_due_cards_counts_batch(session).get(user.id, 0)
    assert actual == expected
    assert batched == actual
    assert actual == 2


def test_get_due_cards_count_zero_without_learning_language(test_user):
    user, _ = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        db_user.lang_learning = ""
        session.add(db_user)
        session.commit()
        assert get_due_cards_count(session, user.id) == 0
