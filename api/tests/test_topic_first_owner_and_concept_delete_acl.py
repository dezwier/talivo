"""Topic first-owner identity and concept delete ACL across shared topics."""

import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.security import create_access_token
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Concept, ConceptTopic, Topic, UserLemmaScript, UserTopic
from app.models.models import Lemma
from conftest import _create_user, engine


def _auth_headers(user_id: int) -> dict:
    token = create_access_token(data={"sub": str(user_id)})
    return {"Authorization": f"Bearer {token}"}


def test_older_co_owner_cannot_become_first_owner_and_delete_topic(client: TestClient):
    """First owner is the creator, not min(user_id) among accepted co-owners."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        # Create older account first so it has a lower user_id.
        co_owner = _create_user(session, f"old_{suffix}", f"old_{suffix}@example.com")
        session.commit()
        session.refresh(co_owner)

        creator = _create_user(session, f"new_{suffix}", f"new_{suffix}@example.com")
        creator.is_admin = True
        session.add(creator)
        session.commit()
        session.refresh(creator)

        assert co_owner.id < creator.id

        topic = Topic(name=f"FirstOwner_{suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=creator.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )
        session.commit()
        topic_id = topic.id
        creator_id = creator.id
        co_owner_id = co_owner.id

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": co_owner_id, "is_co_owner": True},
        headers=_auth_headers(creator_id),
    )
    assert share.status_code == 200, share.text

    accept = client.post(
        f"/api/v1/topics/{topic_id}/share/accept",
        headers=_auth_headers(co_owner_id),
    )
    assert accept.status_code == 200, accept.text
    assert accept.json()["is_co_owner"] is True

    # Co-owner with lower user_id must not be treated as first owner.
    listed = client.get("/api/v1/topics", headers=_auth_headers(co_owner_id))
    assert listed.status_code == 200
    topic_payload = next(t for t in listed.json()["topics"] if t["id"] == topic_id)
    assert topic_payload["user_is_first_topic_owner"] is False
    assert topic_payload["created_by_user_id"] == creator_id

    delete_as_co = client.delete(
        f"/api/v1/topics/{topic_id}",
        headers=_auth_headers(co_owner_id),
    )
    assert delete_as_co.status_code == 403

    delete_as_creator = client.delete(
        f"/api/v1/topics/{topic_id}",
        headers=_auth_headers(creator_id),
    )
    assert delete_as_creator.status_code == 204


def test_co_owner_delete_concept_unlinks_shared_topic_only(client: TestClient):
    """Co-owner must not wipe a card that also belongs to an unshared private topic."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        co_owner = _create_user(session, f"co_{suffix}", f"co_{suffix}@example.com")
        session.commit()
        session.refresh(co_owner)

        owner = _create_user(session, f"own_{suffix}", f"own_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)

        shared_topic = Topic(name=f"Shared_{suffix}", visibility=TopicVisibility.PRIVATE)
        private_topic = Topic(name=f"Private_{suffix}", visibility=TopicVisibility.PRIVATE)
        session.add_all([shared_topic, private_topic])
        session.flush()

        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=shared_topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=private_topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )

        concept = Concept(user_id=owner.id, term=f"multi_{suffix}")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=shared_topic.id))
        session.add(ConceptTopic(concept_id=concept.id, topic_id=private_topic.id))

        lemma = Lemma(concept_id=concept.id, language_code="en")
        session.add(lemma)
        session.flush()
        session.add(
            UserLemmaScript(
                user_id=owner.id,
                lemma_id=lemma.id,
                script_id=1,
                leitner_bin=3,
            )
        )
        session.commit()

        shared_topic_id = shared_topic.id
        private_topic_id = private_topic.id
        concept_id = concept.id
        owner_id = owner.id
        co_owner_id = co_owner.id
        lemma_id = lemma.id

    share = client.post(
        f"/api/v1/topics/{shared_topic_id}/share",
        json={"target_user_id": co_owner_id, "is_co_owner": True},
        headers=_auth_headers(owner_id),
    )
    assert share.status_code == 200, share.text
    accept = client.post(
        f"/api/v1/topics/{shared_topic_id}/share/accept",
        headers=_auth_headers(co_owner_id),
    )
    assert accept.status_code == 200, accept.text

    delete_resp = client.delete(
        f"/api/v1/concepts/{concept_id}",
        headers=_auth_headers(co_owner_id),
    )
    assert delete_resp.status_code == 204, delete_resp.text

    with Session(engine) as session:
        assert session.get(Concept, concept_id) is not None
        remaining = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
        ).all()
        remaining_topic_ids = {row.topic_id for row in remaining}
        assert remaining_topic_ids == {private_topic_id}
        assert shared_topic_id not in remaining_topic_ids
        progress = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == owner_id,
                UserLemmaScript.lemma_id == lemma_id,
            )
        ).first()
        assert progress is not None
        assert progress.leitner_bin == 3
