"""/dictionary runs as the caller: another user's id only to preview a topic the caller may see."""
import uuid

from factories import bearer, ensure_lang, learn_in, make_card, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import Lemma, Topic
from app.models.user_topic import UserTopic


def _owner_with_topic_card(visibility: TopicVisibility) -> tuple[int, int, str]:
    """(owner id, topic id, card term): the owner's card in their own topic."""
    term = f"secret_{uuid.uuid4().hex[:8]}"
    with Session(engine) as session:
        ensure_lang(session, "en", "English")
        owner = make_user(session, prefix="owner")
        learn_in(session, owner, "en")
        topic = Topic(name=f"t_{term}", visibility=visibility)
        session.add(topic)
        session.flush()
        session.add(UserTopic(user_id=owner.id, topic_id=topic.id, owner=True, liked=False, subscribed=False,
                              shared=False, share_status=TopicShareStatus.NONE.value))
        card = make_card(session, user_id=owner.id, term=term)
        concept_id = session.get(Lemma, card.lemma_id).concept_id
        session.add(ConceptTopic(concept_id=concept_id, topic_id=topic.id))
        session.commit()
        return owner.id, topic.id, term


def _search(client: TestClient, headers: dict, *, user_id: int, term: str, topic_id: int | None) -> list:
    config = {
        "user_id": user_id,
        "visible_languages": "en",
        "topic_ids": str(topic_id) if topic_id else None,
        "include_without_topic": topic_id is None,
        "search": term,
    }
    response = client.post(
        "/api/v1/dictionary",
        json={"filter_config": config, "page": 1, "page_size": 20, "sort_by": "alphabetical"},
        headers=headers,
    )
    assert response.status_code == 200
    return response.json()["items"]


def test_another_users_private_topic_is_not_listed(client: TestClient):
    owner_id, topic_id, term = _owner_with_topic_card(TopicVisibility.PRIVATE)
    stranger = bearer(make_user(prefix="stranger"))
    assert _search(client, stranger, user_id=owner_id, term=term, topic_id=topic_id) == []
    assert _search(client, stranger, user_id=owner_id, term=term, topic_id=None) == []
    assert _search(client, {}, user_id=owner_id, term=term, topic_id=None) == []
    # The owner still sees it.
    assert _search(client, bearer(owner_id), user_id=owner_id, term=term, topic_id=topic_id)


def test_public_topic_previews_as_its_creator(client: TestClient):
    owner_id, topic_id, term = _owner_with_topic_card(TopicVisibility.PUBLIC)
    stranger = bearer(make_user(prefix="stranger"))
    assert _search(client, stranger, user_id=owner_id, term=term, topic_id=topic_id)


def test_pending_share_previews_as_its_creator(client: TestClient):
    owner_id, topic_id, term = _owner_with_topic_card(TopicVisibility.PRIVATE)
    with Session(engine) as session:
        invitee = make_user(session, prefix="invitee")
        session.add(UserTopic(user_id=invitee.id, topic_id=topic_id, owner=False, liked=False, subscribed=False,
                              shared=True, share_status=TopicShareStatus.PENDING.value))
        session.commit()
        invitee_id = invitee.id
    assert _search(client, bearer(invitee_id), user_id=owner_id, term=term, topic_id=topic_id)


def test_single_card_reads_need_the_card_to_be_visible(client):
    """GET /concepts/{id} and /lemmas/concept/{id}: the owner and viewers of a public topic see the
    card; a stranger and a logged-out caller get 404 for a card in no public topic."""
    with Session(engine) as session:
        ensure_lang(session, "en", "English")
        owner, stranger = make_user(session), make_user(session)
        learn_in(session, owner, "en")
        private_id = make_card(session, user_id=owner.id, term="geheim").lemma.concept_id
        public_id = make_card(session, user_id=owner.id, term="open").lemma.concept_id
        topic = Topic(name="Public deck", visibility=TopicVisibility.PUBLIC)
        session.add(topic)
        session.flush()
        session.add(ConceptTopic(concept_id=public_id, topic_id=topic.id))
        session.commit()
        owner_h, stranger_h = bearer(owner), bearer(stranger)
    for path in ("/api/v1/concepts/{}", "/api/v1/lemmas/concept/{}"):
        assert client.get(path.format(private_id), headers=owner_h).status_code == 200
        assert client.get(path.format(private_id), headers=stranger_h).status_code == 404
        assert client.get(path.format(private_id)).status_code == 404
        assert client.get(path.format(public_id), headers=stranger_h).status_code == 200
        assert client.get(path.format(public_id)).status_code == 200


def _widened(client: TestClient, headers: dict, *, user_id: int, term: str, public_topic_id: int) -> list:
    """A preview of a public topic as another user, widened with the app's own-dictionary filters."""
    config = {
        "user_id": user_id,
        "visible_languages": "en",
        "topic_ids": str(public_topic_id),
        "available_topic_ids": str(public_topic_id),
        "include_without_topic": True,
        "search": term,
    }
    response = client.post(
        "/api/v1/dictionary",
        json={"filter_config": config, "page": 1, "page_size": 20, "sort_by": "alphabetical"},
        headers=headers,
    )
    assert response.status_code == 200
    return response.json()["items"]


def test_a_public_topic_preview_never_shows_the_creators_other_cards(client: TestClient):
    """Naming a public topic does not open the rest of that user's dictionary: not their cards
    without a topic, not those in their private topics, logged in or out."""
    owner_id, public_topic_id, _ = _owner_with_topic_card(TopicVisibility.PUBLIC)
    loose = f"loose_{uuid.uuid4().hex[:8]}"
    hidden = f"hidden_{uuid.uuid4().hex[:8]}"
    with Session(engine) as session:
        make_card(session, user_id=owner_id, term=loose)
        private = Topic(name=f"t_{hidden}", visibility=TopicVisibility.PRIVATE)
        session.add(private)
        session.flush()
        session.add(UserTopic(user_id=owner_id, topic_id=private.id, owner=True, liked=False, subscribed=False,
                              shared=False, share_status=TopicShareStatus.NONE.value))
        card = make_card(session, user_id=owner_id, term=hidden)
        session.add(ConceptTopic(concept_id=session.get(Lemma, card.lemma_id).concept_id, topic_id=private.id))
        session.commit()
    stranger = bearer(make_user(prefix="stranger"))
    for headers in ({}, stranger):
        for term in (loose, hidden):
            assert _widened(client, headers, user_id=owner_id, term=term, public_topic_id=public_topic_id) == []
    # The owner's own widened view still has both.
    for term in (loose, hidden):
        assert _widened(client, bearer(owner_id), user_id=owner_id, term=term, public_topic_id=public_topic_id)


def test_public_stats_ignore_the_callers_search(client: TestClient):
    """/user-lemma-stats/public/{id}/summary answers the same whatever the caller searches for."""
    owner_id, _, term = _owner_with_topic_card(TopicVisibility.PRIVATE)

    def summary(search: str | None) -> dict:
        response = client.post(
            f"/api/v1/user-lemma-stats/public/{owner_id}/summary",
            json={"filter_config": {"visible_languages": "en", "search": search}},
        )
        assert response.status_code == 200
        return response.json()

    assert summary(term) == summary("zzzz_no_such_card") == summary(None)
