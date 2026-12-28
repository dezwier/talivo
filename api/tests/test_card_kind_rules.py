"""Kind on create and update: a card is a words or a sentences card, and its decks are of its kind."""
import uuid
from unittest.mock import patch

import pytest
from factories import make_concept, make_topic, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session, select, update

from app.core.database import engine
from app.models.models import Concept, ConceptTopic, Topic, UserTopic


def _deck(user, name: str, word_type: str = "sentences") -> int:
    with Session(engine) as session:
        return make_topic(session, owner=user, name=name, word_type=word_type).id


def _create_card(client: TestClient, headers: dict, **body):
    return client.post("/api/v1/concepts/generate-only", json={"term": "dog", **body}, headers=headers)


def _new_deck(client: TestClient, headers: dict, user_id: int, **body) -> dict:
    response = client.post("/api/v1/topics", json={"user_id": user_id, **body}, headers=headers)
    assert response.status_code == 201
    return response.json()


def _linked_topic_ids(concept_id: int) -> set[int]:
    with Session(engine) as session:
        links = session.exec(select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)).all()
        return {link.topic_id for link in links}


def test_create_card_takes_kind(client: TestClient, auth_headers: dict):
    response = _create_card(client, auth_headers, kind="words")

    assert response.status_code == 201
    assert response.json()["concept"]["kind"] == "words"
    with Session(engine) as session:
        concept = session.get(Concept, response.json()["concept"]["id"])
        assert concept.kind == "words"
        assert concept.needs_classification is True


@pytest.mark.parametrize("deck_kind", [None, "words", "sentences"])
def test_create_without_kind_is_not_classified(client: TestClient, test_user, deck_kind):
    """An app version from before the kinds: its cards stay sentence cards nobody is asked about."""
    from app.services.lemma_service.generation_context import load_lemma_generation_context

    user, headers = test_user
    topic_ids = [_deck(user, "Deck", deck_kind)] if deck_kind else None

    concept_id = _create_card(client, headers, topic_ids=topic_ids).json()["concept"]["id"]

    with patch("app.services.lemma_service.classification.classify_card_text") as classify, \
            Session(engine) as session:
        context = load_lemma_generation_context(session, concept_id=concept_id, term="")
    classify.assert_not_called()
    assert context.entry_kind == "sentence"
    with Session(engine) as session:
        concept = session.get(Concept, concept_id)
        assert (concept.needs_classification, concept.kind_suggestion) == (False, None)


def test_create_without_kind_follows_its_deck(client: TestClient, test_user):
    user, headers = test_user
    words_deck = _deck(user, "Nouns", "words")

    in_deck = _create_card(client, headers, topic_ids=[words_deck])
    loose = _create_card(client, headers)

    assert in_deck.json()["concept"]["kind"] == "words"
    assert loose.json()["concept"]["kind"] == "sentences"


@pytest.mark.parametrize(
    ("kind", "deck_kinds", "message"),
    [
        ("words", ["sentences"], 'A words card cannot be in the sentences deck "Deck sentences"'),
        ("sentences", ["words"], 'A sentences card cannot be in the words deck "Deck words"'),
        (None, ["words", "sentences"], 'A words card cannot be in the sentences deck "Deck sentences"'),
    ],
)
def test_create_into_deck_of_other_kind_is_400(client: TestClient, test_user, kind, deck_kinds, message):
    user, headers = test_user
    topic_ids = [_deck(user, f"Deck {deck_kind}", deck_kind) for deck_kind in deck_kinds]

    response = _create_card(client, headers, kind=kind, topic_ids=topic_ids)

    assert response.status_code == 400
    assert response.json()["detail"] == message
    with Session(engine) as session:
        assert session.exec(select(Concept)).all() == []


def test_update_with_decks_of_both_kinds_is_400_and_changes_nothing(client: TestClient, test_user):
    user, headers = test_user
    words_deck = _deck(user, "Nouns", "words")
    sentences_deck = _deck(user, "Trip")
    with Session(engine) as session:
        concept_id = make_concept(
            session, user_id=user.id, term="dog", kind="words", topic_ids=[words_deck]
        ).id

    response = client.put(
        f"/api/v1/concepts/{concept_id}",
        json={"term": "cat", "topic_ids": [words_deck, sentences_deck]},
        headers=headers,
    )

    assert response.status_code == 400
    assert response.json()["detail"] == 'A words card cannot be in the sentences deck "Trip"'
    assert _linked_topic_ids(concept_id) == {words_deck}
    with Session(engine) as session:
        assert session.get(Concept, concept_id).term == "dog"


def test_update_within_the_cards_kind_moves_it(client: TestClient, test_user):
    user, headers = test_user
    first, second = _deck(user, "Nouns", "words"), _deck(user, "Verbs", "words")
    with Session(engine) as session:
        concept_id = make_concept(session, user_id=user.id, term="dog", kind="words", topic_ids=[first]).id

    response = client.put(f"/api/v1/concepts/{concept_id}", json={"topic_ids": [second]}, headers=headers)

    assert response.status_code == 200
    assert response.json()["kind"] == "words"
    assert _linked_topic_ids(concept_id) == {second}


def test_dictionary_items_carry_kind(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        make_concept(session, user_id=user.id, term="dog", kind="words")

    filters = {"user_id": user.id, "visible_languages": "en", "include_without_topic": True, "only_own_concepts": True}

    response = client.post("/api/v1/dictionary", json={"filter_config": filters}, headers=headers)

    assert response.status_code == 200
    assert [item["kind"] for item in response.json()["items"]] == ["words"]


def test_create_deck_takes_word_type(client: TestClient, test_user):
    user, headers = test_user

    words = _new_deck(client, headers, user.id, name="Verbs", word_type="words")
    default = _new_deck(client, headers, user.id, name="Sayings")

    assert words["word_type"] == "words"
    assert default["word_type"] == "sentences"


def test_same_name_in_other_kind_is_a_new_deck(client: TestClient, test_user):
    user, headers = test_user
    sentences_deck = _deck(user, "Trip")

    words = _new_deck(client, headers, user.id, name="Trip", word_type="words")

    assert words["id"] != sentences_deck
    assert _new_deck(client, headers, user.id, name="trip", word_type="words")["id"] == words["id"]
    assert _new_deck(client, headers, user.id, name="Trip")["id"] == sentences_deck


def test_deck_without_word_type_is_a_sentences_deck(client: TestClient, test_user):
    user, headers = test_user
    old_deck = _deck(user, "Old")
    with Session(engine) as session:
        session.exec(update(Topic).where(Topic.id == old_deck).values(word_type=None))
        session.commit()

    assert _new_deck(client, headers, user.id, name="Old")["id"] == old_deck
    listed = client.get(
        "/api/v1/topics", params={"only_own": True, "word_type": "sentences"}, headers=headers
    ).json()["topics"]
    assert [(topic["id"], topic["word_type"]) for topic in listed] == [(old_deck, "sentences")]
    assert _create_card(client, headers, kind="sentences", topic_ids=[old_deck]).status_code == 201


@pytest.mark.parametrize(
    ("path", "params"),
    [
        ("/api/v1/topics", {"only_own": True}),
        ("/api/v1/topics", {}),
        ("/api/v1/topics/your-islands", {"limit": 10}),
    ],
)
def test_own_decks_filter_by_word_type(client: TestClient, test_user, path, params):
    user, headers = test_user
    suffix = uuid.uuid4().hex[:6]
    words_deck = _deck(user, f"Nouns {suffix}", "words")
    _deck(user, f"Trip {suffix}")

    response = client.get(path, params={**params, "word_type": "words"}, headers=headers)

    assert response.status_code == 200
    assert [topic["id"] for topic in response.json()["topics"]] == [words_deck]


def test_shared_with_me_filters_by_word_type(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        owner = make_user(session, prefix="sharer")
        ids = {}
        for kind in ("words", "sentences"):
            topic = make_topic(session, owner=owner, name=f"Shared {kind}", word_type=kind)
            session.add(UserTopic(user_id=user.id, topic_id=topic.id, shared=True, share_status="accepted"))
            session.commit()
            ids[kind] = topic.id

    response = client.get("/api/v1/topics/shared-with-me", params={"word_type": "words"}, headers=headers)

    assert response.status_code == 200
    assert [topic["id"] for topic in response.json()["topics"]] == [ids["words"]]
