"""Lemma generation must require concept edit permission (not mere dictionary visibility)."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.security import create_access_token
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Concept, ConceptTopic, Topic, UserTopic
from app.services.concept_service import user_can_generate_lemma_for_concept
from conftest import _create_user, engine


def test_user_can_generate_lemma_requires_edit_not_visibility(client: TestClient):
    """Dictionary-visible viewer must not be allowed to overwrite shared lemmas."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"lg_own_{suffix}", f"lg_own_{suffix}@example.com")
        viewer = _create_user(session, f"lg_view_{suffix}", f"lg_view_{suffix}@example.com")

        topic = Topic(name=f"SharedGen_{suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        session.add(
            UserTopic(
                user_id=viewer.id,
                topic_id=topic.id,
                owner=False,
                liked=False,
                subscribed=False,
                shared=True,
                share_status=TopicShareStatus.ACCEPTED.value,
                share_requested_by_user_id=owner.id,
            )
        )
        concept = Concept(user_id=owner.id, term="shared-card")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()
        session.refresh(concept)
        session.refresh(owner)
        session.refresh(viewer)

        assert user_can_generate_lemma_for_concept(session, concept.id, owner.id) is True
        assert user_can_generate_lemma_for_concept(session, concept.id, viewer.id) is False


def test_lemma_generate_forbidden_for_shared_topic_viewer(client: TestClient):
    """POST /lemma/generate with concept_id returns 403 for a non-editor viewer."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"lg2_own_{suffix}", f"lg2_own_{suffix}@example.com")
        viewer = _create_user(session, f"lg2_view_{suffix}", f"lg2_view_{suffix}@example.com")
        topic = Topic(name=f"SharedGen2_{suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        session.add(
            UserTopic(
                user_id=viewer.id,
                topic_id=topic.id,
                owner=False,
                liked=False,
                subscribed=False,
                shared=True,
                share_status=TopicShareStatus.ACCEPTED.value,
                share_requested_by_user_id=owner.id,
            )
        )
        concept = Concept(user_id=owner.id, term="alpha")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()
        concept_id = concept.id
        viewer_id = viewer.id

    token = create_access_token(data={"sub": str(viewer_id)})
    response = client.post(
        "/api/v1/lemma/generate",
        json={
            "term": "alpha",
            "target_language": "en",
            "concept_id": concept_id,
        },
        headers={"Authorization": f"Bearer {token}"},
    )
    assert response.status_code == 403
    assert "belong" in response.json()["detail"].lower()
