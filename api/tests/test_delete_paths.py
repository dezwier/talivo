"""Deletes that used to fail or leave rows behind: a lemma with text, an account with exercises
on deleted cards, a topic with notifications."""
from datetime import datetime

from factories import bearer, learn_in, make_card, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    ConceptCreationLog,
    ConceptTopic,
    Exercise,
    Lemma,
    LemmaScript,
    LemmaWord,
    Lesson,
    Topic,
    User,
    UserLemmaScript,
    UserTopic,
)
from app.models.user_notification import UserNotification
from app.services.concept_service import delete_concept_and_associated_resources_no_commit
from app.services.user_service import delete_all_user_data_keep_account, delete_user_account


def _user_with_practised_card(session: Session, prefix: str) -> tuple[int, int, int]:
    """(user id, concept id, lemma id) of a user with one lesson on their own card."""
    user = make_user(session, prefix=prefix)
    learn_in(session, user.id)
    card = make_card(session, user_id=user.id, term=f"{prefix}_word", leitner_bin=1)
    session.add(LemmaWord(lemma_id=card.lemma_id, pos="noun"))
    now = datetime(2026, 1, 1, 10, 0, 0)
    lesson = Lesson(user_id=user.id, learning_language="en", kind="new", start_time=now, end_time=now)
    session.add(lesson)
    session.flush()
    session.add(Exercise(
        user_lemma_script_id=card.id, lesson_id=lesson.id, exercise_type="swipe_exercise",
        result="success", start_time=now, end_time=now,
    ))
    session.commit()
    lemma = session.get(Lemma, card.lemma_id)
    return user.id, lemma.concept_id, lemma.id


def test_delete_lemma_with_text_and_word_features(client: TestClient):
    with Session(engine) as session:
        user_id, _, lemma_id = _user_with_practised_card(session, "lemdel")

    response = client.delete(f"/api/v1/lemmas/{lemma_id}", headers=bearer(user_id))
    assert response.status_code == 204, response.text

    with Session(engine) as session:
        assert session.get(Lemma, lemma_id) is None
        assert session.exec(select(LemmaScript).where(LemmaScript.lemma_id == lemma_id)).first() is None
        assert session.exec(select(LemmaWord).where(LemmaWord.lemma_id == lemma_id)).first() is None
        assert session.exec(select(UserLemmaScript).where(UserLemmaScript.lemma_id == lemma_id)).first() is None
        # The lesson's history stays, without its card.
        assert [e.user_lemma_script_id for e in session.exec(select(Exercise)).all()] == [None]


def test_account_deletion_with_an_exercise_on_a_deleted_card(client: TestClient):
    with Session(engine) as session:
        user_id, concept_id, _ = _user_with_practised_card(session, "orphan")
        delete_concept_and_associated_resources_no_commit(session, concept_id)
        session.commit()
        # The exercise outlived its card: no progress row points at it any more.
        assert [e.user_lemma_script_id for e in session.exec(select(Exercise)).all()] == [None]

    with Session(engine) as session:
        delete_user_account(session, user_id)

    with Session(engine) as session:
        assert session.get(User, user_id) is None
        assert session.exec(select(Exercise)).all() == []
        assert session.exec(select(Lesson)).all() == []


def test_data_reset_deletes_history_and_keeps_the_allowance_counters(client: TestClient):
    with Session(engine) as session:
        user_id, concept_id, _ = _user_with_practised_card(session, "reset")
        delete_concept_and_associated_resources_no_commit(session, concept_id)
        session.add(ConceptCreationLog(user_id=user_id, created_at=datetime.utcnow()))
        session.commit()

    with Session(engine) as session:
        delete_all_user_data_keep_account(session, user_id)

    with Session(engine) as session:
        assert session.get(User, user_id) is not None
        assert session.exec(select(Exercise)).all() == []
        assert session.exec(select(Lesson)).all() == []
        # Resetting your data does not hand out today's generations again.
        assert len(session.exec(select(ConceptCreationLog).where(ConceptCreationLog.user_id == user_id)).all()) == 1


def test_delete_topic_removes_its_notifications(client: TestClient):
    with Session(engine) as session:
        owner = make_user(session, prefix="topic_owner")
        follower = make_user(session, prefix="topic_follower")
        learn_in(session, owner.id)  # the card's script must exist (Postgres checks the key)
        card = make_card(session, user_id=owner.id, term="kept")
        concept_id = session.get(Lemma, card.lemma_id).concept_id
        topic = Topic(name="To delete")
        session.add(topic)
        session.flush()
        session.add(UserTopic(user_id=owner.id, topic_id=topic.id, owner=True))
        session.add(ConceptTopic(concept_id=concept_id, topic_id=topic.id))
        session.add(UserNotification(
            user_id=owner.id, type="topic_followed", topic_id=topic.id, actor_user_id=follower.id,
        ))
        session.commit()
        owner_id, topic_id = owner.id, topic.id

    response = client.delete(f"/api/v1/topics/{topic_id}?delete_cards=false", headers=bearer(owner_id))
    assert response.status_code in (200, 204), response.text

    with Session(engine) as session:
        assert session.get(Topic, topic_id) is None
        assert session.exec(select(UserNotification).where(UserNotification.topic_id == topic_id)).all() == []
        assert session.exec(select(ConceptTopic).where(ConceptTopic.topic_id == topic_id)).all() == []
        assert session.exec(select(Lemma).where(Lemma.concept_id == concept_id)).first() is not None
