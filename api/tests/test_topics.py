"""Topics endpoints: list, get by id, create (auth)."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.security import create_access_token
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import Concept, ConceptTopic, Topic, UserTopic
from conftest import _create_user, engine


def test_get_topics_public_returns_200(client: TestClient):
    """GET /api/v1/topics?only_public=true returns 200 and topics list."""
    response = client.get("/api/v1/topics", params={"only_public": True})
    assert response.status_code == 200
    data = response.json()
    assert "topics" in data
    assert isinstance(data["topics"], list)


def test_get_topics_public_orders_by_followers_then_name(client: TestClient):
    """GET /api/v1/topics?only_public=true sorts followers desc, then name asc."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"pubsort_{suffix}", f"pubsort_{suffix}@example.com")
        follower_a = _create_user(session, f"fa_{suffix}", f"fa_{suffix}@example.com")
        follower_b = _create_user(session, f"fb_{suffix}", f"fb_{suffix}@example.com")

        topic_low = Topic(name="Zebra Deck", visibility=TopicVisibility.PUBLIC)
        topic_high = Topic(name="Apple Deck", visibility=TopicVisibility.PUBLIC)
        topic_tie_b = Topic(name="Beta Deck", visibility=TopicVisibility.PUBLIC)
        topic_tie_a = Topic(name="Alpha Deck", visibility=TopicVisibility.PUBLIC)
        session.add_all([topic_low, topic_high, topic_tie_b, topic_tie_a])
        session.flush()

        for topic in (topic_low, topic_high, topic_tie_b, topic_tie_a):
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

        for follower in (follower_a, follower_b):
            session.add(
                UserTopic(
                    user_id=follower.id,
                    topic_id=topic_high.id,
                    owner=False,
                    liked=False,
                    subscribed=True,
                    shared=False,
                )
            )
        session.add(
            UserTopic(
                user_id=follower_a.id,
                topic_id=topic_tie_b.id,
                owner=False,
                liked=False,
                subscribed=True,
                shared=False,
            )
        )
        session.add(
            UserTopic(
                user_id=follower_a.id,
                topic_id=topic_tie_a.id,
                owner=False,
                liked=False,
                subscribed=True,
                shared=False,
            )
        )
        session.commit()

        expected_ids = [topic_high.id, topic_tie_a.id, topic_tie_b.id, topic_low.id]

    response = client.get("/api/v1/topics", params={"only_public": True})
    assert response.status_code == 200
    topics = response.json()["topics"]
    returned_ids = [t["id"] for t in topics if t["id"] in expected_ids]
    assert returned_ids == expected_ids


def test_get_topics_public_filters_by_word_type(client: TestClient):
    """GET /api/v1/topics?only_public=true&word_type= filters by deck kind."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"wt_{suffix}", f"wt_{suffix}@example.com")
        words_topic = Topic(
            name=f"Oxford A1 - Nouns {suffix}",
            visibility=TopicVisibility.PUBLIC,
            word_type=TopicWordType.WORDS,
        )
        sentences_topic = Topic(
            name=f"Travel Phrases {suffix}",
            visibility=TopicVisibility.PUBLIC,
            word_type=TopicWordType.SENTENCES,
        )
        session.add_all([words_topic, sentences_topic])
        session.flush()
        for topic in (words_topic, sentences_topic):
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
        session.commit()
        words_id = words_topic.id
        sentences_id = sentences_topic.id

    words_response = client.get(
        "/api/v1/topics",
        params={"only_public": True, "word_type": "words"},
    )
    assert words_response.status_code == 200
    words_ids = {t["id"] for t in words_response.json()["topics"]}
    assert words_id in words_ids
    assert sentences_id not in words_ids

    sentences_response = client.get(
        "/api/v1/topics",
        params={"only_public": True, "word_type": "sentences"},
    )
    assert sentences_response.status_code == 200
    sentences_ids = {t["id"] for t in sentences_response.json()["topics"]}
    assert sentences_id in sentences_ids
    assert words_id not in sentences_ids


def test_post_topic_defaults_word_type_to_sentences(client: TestClient, test_user, auth_headers: dict):
    """POST /api/v1/topics always sets word_type to sentences for user-created topics."""
    user, _ = test_user
    response = client.post(
        "/api/v1/topics",
        json={
            "name": f"Default Word Type {uuid.uuid4().hex[:8]}",
            "description": "Desc",
            "icon": None,
            "user_id": user.id,
            "visibility": "private",
        },
        headers=auth_headers,
    )
    assert response.status_code == 201
    assert response.json()["word_type"] == "sentences"

    override_response = client.post(
        "/api/v1/topics",
        json={
            "name": f"Override Word Type {uuid.uuid4().hex[:8]}",
            "description": "Desc",
            "icon": None,
            "user_id": user.id,
            "visibility": "private",
            "word_type": "words",
        },
        headers=auth_headers,
    )
    assert override_response.status_code == 201
    assert override_response.json()["word_type"] == "sentences"


def test_get_topics_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """GET /api/v1/topics with auth returns 200."""
    response = client.get(
        "/api/v1/topics",
        params={"only_own": False, "only_public": False},
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "topics" in data


def test_get_topics_own_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """GET /api/v1/topics?only_own=true with auth returns 200."""
    response = client.get(
        "/api/v1/topics",
        params={"only_own": True},
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "topics" in data
    assert isinstance(data["topics"], list)


def test_post_topic_requires_auth(client: TestClient):
    """POST /api/v1/topics without token returns 401 or 403."""
    response = client.post(
        "/api/v1/topics",
        json={"name": "Test Topic", "description": "", "visibility": "private"},
    )
    assert response.status_code in (401, 403)


def test_post_topic_with_auth_returns_201(client: TestClient, test_user, auth_headers: dict):
    """POST /api/v1/topics with auth creates topic and returns 201."""
    user, _ = test_user
    response = client.post(
        "/api/v1/topics",
        json={
            "name": "Test Island",
            "description": "Desc",
            "icon": None,
            "user_id": user.id,
            "visibility": "private",
        },
        headers=auth_headers,
    )
    assert response.status_code == 201
    data = response.json()
    assert data["name"] == "Test Island"
    assert "id" in data


def test_get_topic_by_id_returns_200(client: TestClient, test_user, auth_headers: dict):
    """Create topic then GET /api/v1/topics/{id} returns 200."""
    user, _ = test_user
    create = client.post(
        "/api/v1/topics",
        json={
            "name": "Get By Id Topic",
            "description": "",
            "icon": None,
            "user_id": user.id,
            "visibility": "private",
        },
        headers=auth_headers,
    )
    assert create.status_code == 201
    topic_id = create.json()["id"]
    response = client.get(f"/api/v1/topics/{topic_id}", headers=auth_headers)
    assert response.status_code == 200
    assert response.json()["id"] == topic_id
    assert response.json()["name"] == "Get By Id Topic"


def test_get_private_topic_by_id_not_shared_returns_404(client: TestClient):
    """Another user cannot fetch a private topic that was not shared."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"owner_{suffix}", f"owner_{suffix}@example.com")
        outsider = _create_user(session, f"outsider_{suffix}", f"outsider_{suffix}@example.com")
        topic = Topic(name="Private Hidden", visibility=TopicVisibility.PRIVATE)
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
        session.commit()
        topic_id = topic.id
        outsider_id = outsider.id

    outsider_token = create_access_token(data={"sub": str(outsider_id)})
    outsider_headers = {"Authorization": f"Bearer {outsider_token}"}

    response = client.get(f"/api/v1/topics/{topic_id}", headers=outsider_headers)
    assert response.status_code == 404


def test_get_topics_excludes_private_subscribed_rows_without_share(client: TestClient):
    """Legacy subscribed rows must not grant access to private topics."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"owner2_{suffix}", f"owner2_{suffix}@example.com")
        talivo = _create_user(session, f"talivo_{suffix}", f"talivo_{suffix}@example.com")
        topic = Topic(name="Dino Mio", visibility=TopicVisibility.PRIVATE)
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
        # Simulate legacy/bad data where private topic has subscribed=True.
        session.add(
            UserTopic(
                user_id=talivo.id,
                topic_id=topic.id,
                owner=False,
                liked=False,
                subscribed=True,
                shared=False,
            )
        )
        session.commit()
        topic_id = topic.id
        talivo_id = talivo.id

    talivo_token = create_access_token(data={"sub": str(talivo_id)})
    talivo_headers = {"Authorization": f"Bearer {talivo_token}"}

    response = client.get("/api/v1/topics", headers=talivo_headers)
    assert response.status_code == 200
    topic_ids = [t["id"] for t in response.json()["topics"]]
    assert topic_id not in topic_ids


def test_get_topics_excludes_private_when_non_creator_owner_row_exists(client: TestClient):
    """Legacy owner=true row for non-creator must not expose private topic."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        dezwier = _create_user(session, f"dezwier_{suffix}", f"dezwier_{suffix}@example.com")
        talivo = _create_user(session, f"talivo2_{suffix}", f"talivo2_{suffix}@example.com")
        topic = Topic(name="Work", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        # Real creator
        session.add(
            UserTopic(
                user_id=dezwier.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        # Bad legacy row: non-creator incorrectly marked owner
        session.add(
            UserTopic(
                user_id=talivo.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        session.commit()
        topic_id = topic.id
        talivo_id = talivo.id

    talivo_token = create_access_token(data={"sub": str(talivo_id)})
    talivo_headers = {"Authorization": f"Bearer {talivo_token}"}

    response = client.get("/api/v1/topics", headers=talivo_headers)
    assert response.status_code == 200
    topic_ids = [t["id"] for t in response.json()["topics"]]
    assert topic_id not in topic_ids


def test_get_topics_only_own_excludes_private_when_non_creator_owner_row_exists(client: TestClient):
    """only_own should only include first-owner topics."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        dezwier = _create_user(session, f"dezwier2_{suffix}", f"dezwier2_{suffix}@example.com")
        talivo = _create_user(session, f"talivo3_{suffix}", f"talivo3_{suffix}@example.com")
        topic = Topic(name="Languages", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=dezwier.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        session.add(
            UserTopic(
                user_id=talivo.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        session.commit()
        topic_id = topic.id
        talivo_id = talivo.id

    talivo_token = create_access_token(data={"sub": str(talivo_id)})
    talivo_headers = {"Authorization": f"Bearer {talivo_token}"}

    response = client.get("/api/v1/topics", params={"only_own": True}, headers=talivo_headers)
    assert response.status_code == 200
    topic_ids = [t["id"] for t in response.json()["topics"]]
    assert topic_id not in topic_ids


def test_put_topic_forbidden_for_non_creator_legacy_owner_row(client: TestClient):
    """Non-creator with bad owner=true row cannot update private topic."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        dezwier = _create_user(session, f"dezwier3_{suffix}", f"dezwier3_{suffix}@example.com")
        talivo = _create_user(session, f"talivo4_{suffix}", f"talivo4_{suffix}@example.com")
        topic = Topic(name="Dino Mio", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=dezwier.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        # Simulate corrupted owner row for non-creator.
        session.add(
            UserTopic(
                user_id=talivo.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        session.commit()
        topic_id = topic.id
        talivo_id = talivo.id

    talivo_token = create_access_token(data={"sub": str(talivo_id)})
    talivo_headers = {"Authorization": f"Bearer {talivo_token}"}

    response = client.put(
        f"/api/v1/topics/{topic_id}",
        json={"name": "ShouldNotWork"},
        headers=talivo_headers,
    )
    assert response.status_code == 403


def test_post_leave_shared_as_owner_returns_400(
    client: TestClient, test_user, auth_headers: dict
):
    """Recipient-only endpoint: owner gets 400."""
    user, _ = test_user
    create = client.post(
        "/api/v1/topics",
        json={
            "name": "Private For Leave",
            "description": "",
            "icon": None,
            "user_id": user.id,
            "visibility": "private",
        },
        headers=auth_headers,
    )
    assert create.status_code == 201
    topic_id = create.json()["id"]
    response = client.post(
        f"/api/v1/topics/{topic_id}/leave-shared",
        headers=auth_headers,
    )
    assert response.status_code == 400
    assert "owner" in response.json()["detail"].lower()


def test_post_leave_shared_without_share_returns_404(
    client: TestClient, test_user, auth_headers: dict
):
    """Another user's private topic: not shared with caller -> 404."""
    user_a, headers_a = test_user
    create = client.post(
        "/api/v1/topics",
        json={
            "name": "Not Shared With B",
            "description": "",
            "icon": None,
            "user_id": user_a.id,
            "visibility": "private",
        },
        headers=headers_a,
    )
    assert create.status_code == 201
    topic_id = create.json()["id"]

    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user_b = _create_user(
            session,
            username=f"other_{suffix}",
            email=f"other_{suffix}@example.com",
        )
    token_b = create_access_token(data={"sub": str(user_b.id)})
    headers_b = {"Authorization": f"Bearer {token_b}"}

    response = client.post(
        f"/api/v1/topics/{topic_id}/leave-shared",
        headers=headers_b,
    )
    assert response.status_code == 404


def test_post_share_viewer_put_concept_forbidden(client: TestClient):
    """Shared as viewer (not co-owner): cannot update another user's concept on that topic."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"own_{suffix}", f"own_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        viewer = _create_user(session, f"view_{suffix}", f"view_{suffix}@example.com")
        session.commit()
        session.refresh(viewer)

        topic = Topic(name="ShareView", visibility=TopicVisibility.PRIVATE)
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
        concept = Concept(user_id=owner.id, term="alpha")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()
        session.refresh(topic)
        session.refresh(concept)
        topic_id = topic.id
        concept_id = concept.id
        owner_id = owner.id
        viewer_id = viewer.id

    token_o = create_access_token(data={"sub": str(owner_id)})
    token_v = create_access_token(data={"sub": str(viewer_id)})
    headers_o = {"Authorization": f"Bearer {token_o}"}
    headers_v = {"Authorization": f"Bearer {token_v}"}

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": viewer_id, "is_co_owner": False},
        headers=headers_o,
    )
    assert share.status_code == 200

    upd = client.put(
        f"/api/v1/concepts/{concept_id}",
        json={"term": "beta"},
        headers=headers_v,
    )
    assert upd.status_code == 403


def test_post_share_co_owner_put_concept_ok(client: TestClient):
    """Shared as co-owner: can update another user's concept on that topic."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"own2_{suffix}", f"own2_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        co_owner = _create_user(session, f"co_{suffix}", f"co_{suffix}@example.com")
        session.commit()
        session.refresh(co_owner)

        topic = Topic(name="ShareCo", visibility=TopicVisibility.PRIVATE)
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
        concept = Concept(user_id=owner.id, term="gamma")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()
        session.refresh(topic)
        session.refresh(concept)
        topic_id = topic.id
        concept_id = concept.id
        owner_id = owner.id
        co_id = co_owner.id

    token_o = create_access_token(data={"sub": str(owner_id)})
    token_c = create_access_token(data={"sub": str(co_id)})
    headers_o = {"Authorization": f"Bearer {token_o}"}
    headers_c = {"Authorization": f"Bearer {token_c}"}

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": co_id, "is_co_owner": True},
        headers=headers_o,
    )
    assert share.status_code == 200

    accept = client.post(
        f"/api/v1/topics/{topic_id}/share/accept",
        headers=headers_c,
    )
    assert accept.status_code == 200

    upd = client.put(
        f"/api/v1/concepts/{concept_id}",
        json={"term": "delta"},
        headers=headers_c,
    )
    assert upd.status_code == 200
    assert upd.json()["term"] == "delta"


def test_post_leave_shared_as_co_owner_returns_200(client: TestClient):
    """Co-owner (not first owner) can leave a shared private topic."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"own3_{suffix}", f"own3_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        co_owner = _create_user(session, f"co2_{suffix}", f"co2_{suffix}@example.com")
        session.commit()
        session.refresh(co_owner)

        topic = Topic(name="LeaveCo", visibility=TopicVisibility.PRIVATE)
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
        session.commit()
        session.refresh(topic)
        topic_id = topic.id
        owner_id = owner.id
        co_id = co_owner.id

    token_o = create_access_token(data={"sub": str(owner_id)})
    token_c = create_access_token(data={"sub": str(co_id)})
    headers_o = {"Authorization": f"Bearer {token_o}"}
    headers_c = {"Authorization": f"Bearer {token_c}"}

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": co_id, "is_co_owner": True},
        headers=headers_o,
    )
    assert share.status_code == 200

    accept = client.post(
        f"/api/v1/topics/{topic_id}/share/accept",
        headers=headers_c,
    )
    assert accept.status_code == 200

    leave = client.post(
        f"/api/v1/topics/{topic_id}/leave-shared",
        headers=headers_c,
    )
    assert leave.status_code == 200


def test_put_topic_as_co_owner_updates_name(client: TestClient):
    """Co-owner may update topic settings (PUT)."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"own4_{suffix}", f"own4_{suffix}@example.com")
        owner.is_admin = True
        session.add(owner)
        session.commit()
        session.refresh(owner)
        co_owner = _create_user(session, f"co3_{suffix}", f"co3_{suffix}@example.com")
        session.commit()
        session.refresh(co_owner)

        topic = Topic(name="CoEdit", visibility=TopicVisibility.PRIVATE)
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
        session.commit()
        session.refresh(topic)
        topic_id = topic.id
        owner_id = owner.id
        co_id = co_owner.id

    token_o = create_access_token(data={"sub": str(owner_id)})
    token_c = create_access_token(data={"sub": str(co_id)})
    headers_o = {"Authorization": f"Bearer {token_o}"}
    headers_c = {"Authorization": f"Bearer {token_c}"}

    share = client.post(
        f"/api/v1/topics/{topic_id}/share",
        json={"target_user_id": co_id, "is_co_owner": True},
        headers=headers_o,
    )
    assert share.status_code == 200

    accept = client.post(
        f"/api/v1/topics/{topic_id}/share/accept",
        headers=headers_c,
    )
    assert accept.status_code == 200

    upd = client.put(
        f"/api/v1/topics/{topic_id}",
        json={"name": "CoEditedName"},
        headers=headers_c,
    )
    assert upd.status_code == 200
    assert upd.json()["name"] == "CoEditedName"
