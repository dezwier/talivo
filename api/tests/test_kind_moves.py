"""Moving a card or a deck between the words and the sentences subject."""
from datetime import datetime

import pytest
from factories import bearer, ensure_script, make_admin, make_card, make_concept, make_topic, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, ConceptTopic, Lemma, Topic, User, UserLemmaScript, UserTopic


def _user() -> User:
    return make_user()


def _deck(owner: User, name: str, word_type: str = "sentences", visibility: str = "private") -> int:
    with Session(engine) as session:
        return make_topic(session, owner=owner, name=name, word_type=word_type, visibility=visibility).id


def _card(user: User, term: str, *topic_ids: int, kind: str = "sentences") -> int:
    with Session(engine) as session:
        return make_concept(session, user_id=user.id, term=term, kind=kind, topic_ids=topic_ids).id


def _co_own(user: User, topic_id: int, shared_by: User) -> None:
    with Session(engine) as session:
        session.add(UserTopic(user_id=user.id, topic_id=topic_id, owner=True, shared=True,
                              share_status="accepted", share_requested_by_user_id=shared_by.id))
        session.commit()


def _state(*concept_ids: int) -> dict[int, tuple[str, str | None, set[int]]]:
    """(kind, kind_suggestion, deck ids) of each card."""
    with Session(engine) as session:
        state = {}
        for concept_id in concept_ids:
            concept = session.get(Concept, concept_id)
            links = session.exec(select(ConceptTopic.topic_id).where(ConceptTopic.concept_id == concept_id)).all()
            state[concept_id] = (concept.kind, concept.kind_suggestion, set(links))
        return state


def _deck_kind(topic_id: int) -> str:
    with Session(engine) as session:
        return session.get(Topic, topic_id).word_type


def _move_deck(client: TestClient, user: User, topic_id: int, kind: str = "words", **body):
    return client.post(f"/api/v1/topics/{topic_id}/move-kind", json={"kind": kind, **body}, headers=bearer(user))


def _move_card(client: TestClient, user: User, concept_id: int, kind: str = "words", **body):
    return client.post(f"/api/v1/concepts/{concept_id}/move-kind", json={"kind": kind, **body}, headers=bearer(user))


def _counts(kind: str = "words", moved: int = 0, dropped: int = 0, left: list | None = None, hidden: int = 0) -> dict:
    return {"kind": kind, "moved_cards": moved, "dropped_cards": dropped, "left_decks": left or [],
            "hidden_left_decks": hidden}


def _mixed_deck() -> dict:
    """The owner's deck D with three own cards (one also in the owner's deck E) and one of
    another user's, which is also in E."""
    owner, other = _user(), _user()
    d, e = _deck(owner, "D"), _deck(owner, "E")
    own = [_card(owner, "one", d), _card(owner, "two", d), _card(owner, "three", d, e)]
    foreign = _card(other, "four", d, e)
    with Session(engine) as session:
        concept = session.get(Concept, own[0])
        concept.kind_suggestion = "words"
        session.add(concept)
        session.commit()
    return {"owner": owner, "d": d, "e": e, "own": own, "foreign": foreign}


def test_dry_run_counts_and_changes_nothing(client: TestClient):
    deck = _mixed_deck()
    before = _state(*deck["own"], deck["foreign"])

    response = _move_deck(client, deck["owner"], deck["d"], dry_run=True)

    assert response.status_code == 200
    assert response.json() == _counts(moved=3, dropped=1, left=[{"topic_id": deck["e"], "name": "E", "cards": 1}])
    assert _state(*deck["own"], deck["foreign"]) == before
    assert _deck_kind(deck["d"]) == "sentences"


def test_deck_move_applies_the_same_plan(client: TestClient):
    deck = _mixed_deck()
    d, e, own, foreign = deck["d"], deck["e"], deck["own"], deck["foreign"]

    response = _move_deck(client, deck["owner"], d)

    assert response.status_code == 200
    assert response.json() == _counts(moved=3, dropped=1, left=[{"topic_id": e, "name": "E", "cards": 1}])
    assert _deck_kind(d) == "words"
    assert _deck_kind(e) == "sentences"
    assert _state(*own) == {concept_id: ("words", None, {d}) for concept_id in own}
    # The other user's card only leaves the moved deck.
    assert _state(foreign) == {foreign: ("sentences", None, {e})}


def test_move_keeps_progress(client: TestClient):
    owner = _user()
    d = _deck(owner, "D")
    with Session(engine) as session:
        ensure_script(session, "en", script_id=1)
        card = make_card(session, user_id=owner.id, term="hello", leitner_bin=4,
                         next_review_at=datetime(2030, 1, 2, 3, 4, 5))
        concept_id = session.exec(select(Lemma.concept_id).where(Lemma.id == card.lemma_id)).one()
        session.add(ConceptTopic(concept_id=concept_id, topic_id=d))
        session.commit()

    def progress() -> list[dict]:
        with Session(engine) as session:
            return [row.model_dump() for row in session.exec(select(UserLemmaScript)).all()]

    before = progress()

    assert _move_deck(client, owner, d).status_code == 200
    assert progress() == before
    assert _move_card(client, owner, concept_id, "sentences").status_code == 200
    assert progress() == before


def test_card_move_leaves_its_decks(client: TestClient):
    owner = _user()
    d, e = _deck(owner, "D"), _deck(owner, "E")
    concept_id = _card(owner, "dog", d, e)
    left = [{"topic_id": d, "name": "D", "cards": 1}, {"topic_id": e, "name": "E", "cards": 1}]

    dry = _move_card(client, owner, concept_id, dry_run=True)
    assert dry.json() == _counts(moved=1, left=left)
    assert _state(concept_id) == {concept_id: ("sentences", None, {d, e})}

    response = _move_card(client, owner, concept_id)

    assert response.status_code == 200
    assert response.json() == _counts(moved=1, left=left)
    assert _state(concept_id) == {concept_id: ("words", None, set())}


@pytest.mark.parametrize("move_the_deck", [True, False])
def test_a_deck_the_mover_cannot_see_is_counted_not_named(client: TestClient, move_the_deck: bool):
    """The card's creator moves it out of another user's private deck; public, shared and
    co-owned decks are named."""
    owner, other = _user(), _user()
    d = _deck(owner, "D")
    secret = _deck(other, "Secret")
    public, co_owned, shared, asked = (_deck(other, "Public", visibility="public"), _deck(other, "Co-owned"),
                                       _deck(other, "Shared"), _deck(other, "Asked"))
    _co_own(owner, co_owned, other)
    with Session(engine) as session:
        for topic_id, status in ((shared, "accepted"), (asked, "pending")):
            session.add(UserTopic(user_id=owner.id, topic_id=topic_id, shared=True, share_status=status,
                                  share_requested_by_user_id=other.id))
        session.commit()
    concept_id = _card(owner, "dog", d, secret, public, co_owned, shared, asked)
    named = [(public, "Public"), (co_owned, "Co-owned"), (shared, "Shared")]
    if not move_the_deck:
        named = [(d, "D"), *named]
    expected = _counts(moved=1, hidden=2, left=[{"topic_id": i, "name": name, "cards": 1} for i, name in named])

    for dry_run in (True, False):
        response = (_move_deck(client, owner, d, dry_run=dry_run) if move_the_deck
                    else _move_card(client, owner, concept_id, dry_run=dry_run))
        assert response.json() == expected
        assert "Secret" not in response.text and "Asked" not in response.text
    assert _state(concept_id) == {concept_id: ("words", None, {d} if move_the_deck else set())}


def test_only_creator_or_admin_moves_a_card(client: TestClient):
    owner, co_owner = _user(), _user()
    d = _deck(owner, "D")
    _co_own(co_owner, d, owner)
    concept_id = _card(owner, "dog", d)

    assert _move_card(client, co_owner, concept_id).status_code == 403
    assert _state(concept_id) == {concept_id: ("sentences", None, {d})}
    assert _move_card(client, owner, 999999).status_code == 404

    admin, _ = make_admin()
    assert _move_card(client, admin, concept_id).status_code == 200
    assert _state(concept_id) == {concept_id: ("words", None, set())}


def test_only_first_owner_or_admin_moves_a_deck(client: TestClient):
    owner, co_owner = _user(), _user()
    d = _deck(owner, "D")
    _co_own(co_owner, d, owner)

    assert _move_deck(client, co_owner, d).status_code == 403
    assert _deck_kind(d) == "sentences"
    assert _move_deck(client, owner, 999999).status_code == 404

    admin, _ = make_admin()
    assert _move_deck(client, admin, d).status_code == 200
    assert _deck_kind(d) == "words"


def test_admin_deck_move_takes_every_card(client: TestClient):
    owner, other = _user(), _user()
    d = _deck(owner, "D")
    cards = [_card(owner, "one", d), _card(other, "two", d)]
    admin, _ = make_admin()

    assert _move_deck(client, admin, d).json() == _counts(moved=2)
    assert _state(*cards) == {concept_id: ("words", None, {d}) for concept_id in cards}


def test_level_deck_and_its_cards_cannot_be_moved(client: TestClient):
    admin, _ = make_admin()
    level = _deck(admin, "A1.1 Vocab", "words", "public")
    concept_id = _card(admin, "dog", level, kind="words")

    assert _move_deck(client, admin, level, "sentences").status_code == 400
    assert _move_card(client, admin, concept_id, "sentences", dry_run=True).status_code == 400
    assert _move_card(client, admin, concept_id, "sentences").status_code == 400
    assert _deck_kind(level) == "words"
    assert _state(concept_id) == {concept_id: ("words", None, {level})}


def test_a_card_in_a_level_deck_only_leaves_the_moved_deck(client: TestClient):
    admin, _ = make_admin()
    level = _deck(admin, "A1.1 Vocab", "words", "public")
    d = _deck(admin, "D", "words")
    concept_id = _card(admin, "dog", level, d, kind="words")

    assert _move_deck(client, admin, d, "sentences").json() == _counts("sentences", dropped=1)
    assert _state(concept_id) == {concept_id: ("words", None, {level})}


@pytest.mark.parametrize("foreign_cards", [0, 2])
def test_empty_deck_and_deck_of_only_foreign_cards(client: TestClient, foreign_cards: int):
    owner, other = _user(), _user()
    d = _deck(owner, "D")
    cards = [_card(other, f"card {number}", d) for number in range(foreign_cards)]

    response = _move_deck(client, owner, d)

    assert response.status_code == 200
    assert response.json() == _counts(dropped=foreign_cards)
    assert _deck_kind(d) == "words"
    assert _state(*cards) == {concept_id: ("sentences", None, set()) for concept_id in cards}


def test_move_to_same_kind_is_a_no_op(client: TestClient):
    owner = _user()
    d = _deck(owner, "D")
    concept_id = _card(owner, "dog", d)

    assert _move_deck(client, owner, d, "sentences").json() == _counts("sentences")
    assert _move_card(client, owner, concept_id, "sentences").json() == _counts("sentences")
    assert _state(concept_id) == {concept_id: ("sentences", None, {d})}


def _admin_edit(client: TestClient, admin_headers: dict, concept_id: int, topic_ids: list[int], term: str = "dog"):
    body = {"term": term, "description": None, "example_sentence": None, "cefr": "A1", "word_type": "noun",
            "attribution": None, "topic_ids": topic_ids}
    return client.patch(f"/api/v1/admin/concepts/{concept_id}", json=body, headers=admin_headers)


def test_admin_edit_into_a_level_deck_makes_a_words_card(client: TestClient):
    admin, headers = make_admin()
    level = _deck(admin, "A1.1 Vocab", "words", "public")
    concept_id = _card(admin, "dog")

    response = _admin_edit(client, headers, concept_id, [level])

    assert response.status_code == 200
    assert _state(concept_id) == {concept_id: ("words", None, {level})}


def test_admin_edit_refuses_decks_of_both_kinds(client: TestClient):
    admin, headers = make_admin()
    words, sentences = _deck(admin, "Nouns", "words"), _deck(admin, "Greetings")
    concept_id = _card(admin, "dog", words, kind="words")

    response = _admin_edit(client, headers, concept_id, [words, sentences], term="cat")

    assert response.status_code == 400
    assert response.json()["detail"] == 'A words card cannot be in the sentences deck "Greetings"'
    assert _state(concept_id) == {concept_id: ("words", None, {words})}
    with Session(engine) as session:
        assert session.get(Concept, concept_id).term == "dog"


@pytest.mark.parametrize("dry_run", [True, False])
def test_a_deck_move_never_makes_a_level_deck(client: TestClient, dry_run: bool):
    admin, _ = make_admin()
    d = _deck(admin, "A1 Vocab", "sentences", "public")
    concept_id = _card(admin, "Good morning", d)

    response = _move_deck(client, admin, d, dry_run=dry_run)

    assert response.status_code == 400
    assert response.json()["detail"] == 'Rename "A1 Vocab" first: a public words deck with that name is a level deck'
    assert _deck_kind(d) == "sentences"
    assert _state(concept_id) == {concept_id: ("sentences", None, {d})}
