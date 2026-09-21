"""Reset-my-data must not cascade through other users' cards or SRS."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.models import Concept, Lemma, Topic, User, UserLemmaScript, UserTopic
from app.services.user_service import delete_all_user_data_keep_account
from conftest import _create_user
from tests.lessons.helpers import _create_concept_unit, _ensure_learning_language_and_script


def test_reset_my_data_keeps_concepts_other_users_are_learning(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"reset_owner_{suffix}", f"reset_owner_{suffix}@example.com"
        )
        other = _create_user(
            session, f"reset_other_{suffix}", f"reset_other_{suffix}@example.com"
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
                leitner_bin=3,
            )
        )
        session.commit()
        owner_id = owner.id
        other_id = other.id

    with Session(engine) as session:
        delete_all_user_data_keep_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is not None
        concept = session.get(Concept, concept_id)
        assert concept is not None
        assert concept.user_id is None
        lemma = session.get(Lemma, lemma_id)
        assert lemma is not None
        other_progress = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == other_id,
                UserLemmaScript.lemma_id == lemma_id,
            )
        ).first()
        assert other_progress is not None
        assert other_progress.leitner_bin == 3
        owner_progress = session.exec(
            select(UserLemmaScript).where(UserLemmaScript.user_id == owner_id)
        ).first()
        assert owner_progress is None


def test_reset_my_data_deletes_private_unshared_concepts(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"reset_priv_{suffix}", f"reset_priv_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, owner.id)
        concept_id, _lemma_id = _create_concept_unit(
            session, owner.id, f"private_{suffix}", with_user_lemma_script=True
        )
        owner_id = owner.id

    with Session(engine) as session:
        delete_all_user_data_keep_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is not None
        assert session.get(Concept, concept_id) is None


def test_reset_my_data_keeps_public_topic_subscribers_have_not_studied(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"reset_pub_{suffix}", f"reset_pub_{suffix}@example.com"
        )
        subscriber = _create_user(
            session, f"reset_sub_{suffix}", f"reset_sub_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, owner.id)
        topic = Topic(
            name=f"Public Deck {suffix}",
            visibility=TopicVisibility.PUBLIC,
        )
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                subscribed=False,
            )
        )
        session.add(
            UserTopic(
                user_id=subscriber.id,
                topic_id=topic.id,
                owner=False,
                subscribed=True,
            )
        )
        concept_id, _lemma_id = _create_concept_unit(
            session, owner.id, f"pub_card_{suffix}", with_user_lemma_script=False
        )
        session.add(ConceptTopic(concept_id=concept_id, topic_id=topic.id))
        session.commit()
        owner_id = owner.id
        subscriber_id = subscriber.id
        topic_id = topic.id

    with Session(engine) as session:
        delete_all_user_data_keep_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(Topic, topic_id) is not None
        concept = session.get(Concept, concept_id)
        assert concept is not None
        assert concept.user_id is None
        subscriber_row = session.get(UserTopic, (subscriber_id, topic_id))
        assert subscriber_row is not None
        assert subscriber_row.subscribed is True
        assert session.get(UserTopic, (owner_id, topic_id)) is None
        links = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
        ).all()
        assert [link.topic_id for link in links] == [topic_id]


def test_reset_my_data_endpoint_preserves_other_user_progress(
    client: TestClient, test_user
):
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        other = _create_user(
            session, f"api_other_{suffix}", f"api_other_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, user.id)
        _ensure_learning_language_and_script(session, other.id)
        concept_id, lemma_id = _create_concept_unit(
            session, user.id, f"api_shared_{suffix}", with_user_lemma_script=True
        )
        session.add(
            UserLemmaScript(
                user_id=other.id,
                lemma_id=lemma_id,
                script_id=1,
                leitner_bin=2,
            )
        )
        session.commit()
        other_id = other.id

    response = client.delete("/api/v1/auth/all-data", headers=headers)
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(User, user.id) is not None
        concept = session.get(Concept, concept_id)
        assert concept is not None
        assert concept.user_id is None
        other_progress = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == other_id,
                UserLemmaScript.lemma_id == lemma_id,
            )
        ).first()
        assert other_progress is not None
        assert other_progress.leitner_bin == 2
