"""A learning language with its own pack order: what its learners see, and that others see no change."""

import uuid

from factories import ensure_lang, ensure_script, learn_in
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import (
    Concept,
    ConceptTopic,
    Lemma,
    LemmaScript,
    PackLanguageOrder,
    Topic,
    User,
    UserLemmaScript,
    UserTopic,
)
from app.services.concept_service.pack_order import pack_keys, pack_positions
from app.services.pack_access import drop_locked
from app.services.pack_view import forget_ordered_languages
from tests.lessons.conftest import FILTER_CONFIG


def _pack(session: Session, name: str) -> int:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.commit()
    return int(topic.id)


def _card(session: Session, user_id: int, term: str, topic_id: int, position: int, place: int) -> int:
    """A card in a shared pack, with an English word, a French one (with a place) and a Dutch one."""
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.flush()
    session.add(ConceptTopic(concept_id=concept.id, topic_id=topic_id, position=position))
    for code, pack_place in (("en", None), ("fr", place), ("nl", None)):
        lemma = Lemma(concept_id=concept.id, language_code=code, status="active", source="test", pack_place=pack_place)
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=1, text=f"{term}-{code}"))
    session.commit()
    return int(concept.id)


def _world(session: Session, user_id: int, learning: str, follow: int = 2):
    """Shared order: ``a`` first in A1.1, ``b`` first in A1.2. French order: ``b`` at place 2
    (A1.1), ``a`` at place 150 (A1.2). The user follows the first ``follow`` packs."""
    for code in ("en", "fr", "nl"):
        ensure_lang(session, code)
        ensure_script(session, code, script_id=1)
    learn_in(session, user_id, learning)
    tag = f"plo{uuid.uuid4().hex[:6]}"
    first, second = _pack(session, "A1.1 Vocab"), _pack(session, "A1.2 Vocab")
    for topic_id in (first, second)[:follow]:
        session.add(UserTopic(user_id=user_id, topic_id=topic_id, subscribed=True))
    a = _card(session, user_id, f"{tag}a", first, 1, 150)
    b = _card(session, user_id, f"{tag}b", second, 1, 2)
    session.add(PackLanguageOrder(language_code="fr", topic_id=first, band="A1", first_place=1))
    session.add(PackLanguageOrder(language_code="fr", topic_id=second, band="A1", first_place=101, is_last=True))
    session.commit()
    forget_ordered_languages()
    return tag, first, second, a, b


def _dictionary(client: TestClient, headers, user_id: int, tag: str, learning: str, topics: list[int]) -> list[dict]:
    response = client.post(
        "/api/v1/dictionary",
        json={
            "filter_config": {
                **FILTER_CONFIG,
                "user_id": user_id,
                "visible_languages": f"en,{learning}",
                "search": tag,
                "topic_ids": ",".join(str(t) for t in topics),
                "include_without_topic": False,
            },
            "page": 1,
            "page_size": 20,
            "sort_by": "pack",
        },
        headers=headers,
    )
    assert response.status_code == 200, response.text
    return response.json()["items"]


def test_dictionary_pack_holds_the_language_cards(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        tag, first, second, a, b = _world(session, user.id, "fr")

    assert [i["concept_term"] for i in _dictionary(client, headers, user.id, tag, "fr", [first])] == [f"{tag}b"]
    both = _dictionary(client, headers, user.id, tag, "fr", [first, second])
    assert [i["concept_term"] for i in both] == [f"{tag}b", f"{tag}a"]
    assert [i["topic_name"] for i in both] == ["A1.1 Vocab", "A1.2 Vocab"]


def test_other_language_learner_unchanged(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        tag, first, second, a, b = _world(session, user.id, "nl")

    assert [i["concept_term"] for i in _dictionary(client, headers, user.id, tag, "nl", [first])] == [f"{tag}a"]
    both = _dictionary(client, headers, user.id, tag, "nl", [first, second])
    assert [i["concept_term"] for i in both] == [f"{tag}a", f"{tag}b"]


def test_pack_keys_and_positions_follow_language(test_user):
    user, _ = test_user
    with Session(engine) as session:
        _, _, _, a, b = _world(session, user.id, "fr")
        assert pack_positions(session, [a, b]) == {a: 1, b: 1}
        assert pack_positions(session, [a, b], "nl") == {a: 1, b: 1}
        assert pack_positions(session, [a, b], "fr") == {a: 50, b: 2}
        keys = pack_keys(session, [a, b], "fr")
        assert keys[b] < keys[a]


def test_free_learner_locked_cards_follow_language(test_user):
    """A1.1 is free: the card at place 2 is open, the one at place 150 is not, though the
    shared order has them the other way round."""
    user, _ = test_user
    with Session(engine) as session:
        _, _, _, a, b = _world(session, user.id, "fr")
        learner = session.get(User, user.id)
        assert drop_locked(session, learner, [a, b]) == [b]
        learn_in(session, user.id, "nl")
        assert drop_locked(session, session.get(User, user.id), [a, b]) == [a]


def test_place_100_is_free_and_101_is_not(test_user):
    user, _ = test_user
    with Session(engine) as session:
        tag, first, second, a, b = _world(session, user.id, "fr")
        last_free = _card(session, user.id, f"{tag}c", second, 2, 100)
        first_locked = _card(session, user.id, f"{tag}d", first, 2, 101)
        assert drop_locked(session, session.get(User, user.id), [last_free, first_locked]) == [last_free]


def test_started_card_stays_after_moving_pack(client: TestClient, test_user):
    """A card the learner already studies keeps passing the filter of the pack it had."""
    user, headers = test_user
    with Session(engine) as session:
        tag, first, second, a, b = _world(session, user.id, "fr", follow=1)
        lemma = session.exec(select(Lemma).where(Lemma.concept_id == a, Lemma.language_code == "fr")).one()
        session.add(UserLemmaScript(user_id=user.id, lemma_id=lemma.id, script_id=1, leitner_bin=1))
        session.commit()

    terms = [i["concept_term"] for i in _dictionary(client, headers, user.id, tag, "fr", [first])]
    assert terms == [f"{tag}b", f"{tag}a"]


def test_following_one_pack_shows_that_pack_of_the_language(client: TestClient, test_user):
    """Following A1.1 only: its French cards, not the cards A1.1 has in the shared order."""
    user, headers = test_user
    with Session(engine) as session:
        tag, first, second, a, b = _world(session, user.id, "fr", follow=1)

    assert [i["concept_term"] for i in _dictionary(client, headers, user.id, tag, "fr", [first])] == [f"{tag}b"]
    assert [i["concept_term"] for i in _dictionary(client, headers, user.id, tag, "fr", [first, second])] == [f"{tag}b"]


def _own_deck(session: Session, user_id: int) -> int:
    topic = Topic(name="mine", visibility=TopicVisibility.PRIVATE, word_type=TopicWordType.WORDS, user_id=user_id)
    session.add(topic)
    session.commit()
    session.add(UserTopic(user_id=user_id, topic_id=topic.id, owner=True, subscribed=True))
    session.commit()
    return int(topic.id)


def _start(session: Session, user_id: int, concept_id: int, **progress) -> None:
    lemma = session.exec(select(Lemma).where(Lemma.concept_id == concept_id, Lemma.language_code == "fr")).one()
    session.add(UserLemmaScript(user_id=user_id, lemma_id=lemma.id, script_id=1, leitner_bin=1, **progress))
    session.commit()


def test_started_card_leaves_when_its_old_pack_is_deselected(client: TestClient, test_user):
    """The filter sheet lists A1.1 and the user's own deck; only the own deck is selected. A card
    they learn from A1.1 (now in A1.2 for French) is not let through as a card of no listed deck."""
    user, headers = test_user
    with Session(engine) as session:
        tag, first, second, a, b = _world(session, user.id, "fr", follow=1)
        own = _own_deck(session, user.id)
        _start(session, user.id, a)

    response = client.post(
        "/api/v1/dictionary",
        json={
            "filter_config": {
                **FILTER_CONFIG, "user_id": user.id, "visible_languages": "en,fr", "search": tag,
                "topic_ids": str(own), "available_topic_ids": f"{first},{own}", "include_without_topic": False,
            },
            "page": 1, "page_size": 20, "sort_by": "pack",
        },
        headers=headers,
    )
    assert response.status_code == 200, response.text
    assert response.json()["items"] == []


def test_topic_counts_match_the_list(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        tag, first, second, a, b = _world(session, user.id, "fr", follow=1)
        _start(session, user.id, a)

    listed = _dictionary(client, headers, user.id, tag, "fr", [first])
    response = client.post(
        "/api/v1/dictionary/topic-counts",
        json={"visible_language_codes": ["en", "fr"], "items": [{"topic_id": first, "user_id": user.id}]},
        headers=headers,
    )
    assert response.status_code == 200, response.text
    assert response.json()["counts"][str(first)] == len(listed) == 2


def test_started_card_of_a_followed_pack_counts_once(client: TestClient, test_user):
    """Both packs followed: a card the learner studies is in its French pack only, not also in
    the pack the shared order gives it, so a pack lists and counts its own cards."""
    user, headers = test_user
    with Session(engine) as session:
        tag, first, second, a, b = _world(session, user.id, "fr", follow=2)
        _start(session, user.id, a)
        _start(session, user.id, b)

    assert [i["concept_term"] for i in _dictionary(client, headers, user.id, tag, "fr", [first])] == [f"{tag}b"]
    assert [i["concept_term"] for i in _dictionary(client, headers, user.id, tag, "fr", [second])] == [f"{tag}a"]
    response = client.post(
        "/api/v1/dictionary/topic-counts",
        json={
            "visible_language_codes": ["en", "fr"],
            "items": [{"topic_id": first, "user_id": user.id}, {"topic_id": second, "user_id": user.id}],
        },
        headers=headers,
    )
    assert response.status_code == 200, response.text
    assert response.json()["counts"] == {str(first): 1, str(second): 1}


def test_due_count_for_all_users_follows_the_language(test_user):
    """A due card of the French A1.1 that the shared order has in a pack the learner does not follow."""
    from datetime import datetime, timedelta

    from app.services.notification_service.due_cards_count import get_due_cards_count, get_due_cards_counts_batch

    user, _ = test_user
    with Session(engine) as session:
        _, _, _, a, b = _world(session, user.id, "fr", follow=1)
        _start(session, user.id, b, next_review_at=datetime.utcnow() - timedelta(hours=1))
        assert get_due_cards_count(session, user.id) == 1
        assert get_due_cards_counts_batch(session)[user.id] == 1
