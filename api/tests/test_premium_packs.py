"""Premium vocab packs: free users follow and learn only the free packs (A1.1)."""
from factories import ensure_lang, ensure_script, learn_in
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import Concept, ConceptImage, ConceptTopic, Lemma, LemmaScript, Topic, UserLemmaScript, UserTopic
from app.services.pack_access import drop_locked, pack_code
from app.services.subscription_service import grant_legacy_subscription
from tests.lessons.conftest import FILTER_CONFIG


def _pack(session: Session, name: str) -> int:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.commit()
    session.refresh(topic)
    assert topic.id is not None
    return topic.id


def _card(session: Session, user_id: int, term: str, *topic_ids: int) -> int:
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.commit()
    session.refresh(concept)
    for topic_id in topic_ids:
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic_id))
    lemma = Lemma(concept_id=concept.id, language_code="en", description=term, status="active", source="test")
    session.add(lemma)
    session.commit()
    session.refresh(lemma)
    session.add(LemmaScript(lemma_id=lemma.id, script_id=ensure_script(session, "en"), text=term))
    session.commit()
    assert concept.id is not None
    return concept.id


def _premium(user_id: int) -> None:
    with Session(engine) as session:
        grant_legacy_subscription(session, user_id)
        session.commit()


def test_pack_code():
    assert pack_code("A1.1 Vocab") == "A1.1"
    assert pack_code("b2.10 Vocab") == "B2.10"
    assert pack_code("A1 Vocab") is None
    assert pack_code("My words") is None


def test_free_user_follows_the_free_pack_not_a_premium_one(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        free_id = _pack(session, "A1.1 Vocab")
        premium_id = _pack(session, "A1.2 Vocab")

    assert client.post(f"/api/v1/topics/{free_id}/subscribe", headers=headers).status_code == 200
    refused = client.post(f"/api/v1/topics/{premium_id}/subscribe", headers=headers)
    assert refused.status_code == 403
    assert refused.json()["detail"] == "premium_required"

    shown = client.get(f"/api/v1/topics/{premium_id}", headers=headers).json()
    assert shown["locked"] is True
    assert client.get(f"/api/v1/topics/{free_id}", headers=headers).json()["locked"] is False


def test_premium_user_follows_every_pack(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        premium_id = _pack(session, "B1.3 Vocab")
    _premium(user.id)

    followed = client.post(f"/api/v1/topics/{premium_id}/subscribe", headers=headers)
    assert followed.status_code == 200
    assert followed.json()["locked"] is False
    assert followed.json()["user_subscribed"] is True


def test_a_free_user_can_stop_following_a_premium_pack(client: TestClient, test_user):
    """Premium ran out: the pack can still be unfollowed."""
    user, headers = test_user
    with Session(engine) as session:
        premium_id = _pack(session, "A2.1 Vocab")
    _premium(user.id)
    assert client.post(f"/api/v1/topics/{premium_id}/subscribe", headers=headers).status_code == 200
    with Session(engine) as session:
        from app.services.subscription_service import revoke_user_subscriber_access

        revoke_user_subscriber_access(session, user.id)
        session.commit()

    left = client.post(f"/api/v1/topics/{premium_id}/subscribe", headers=headers)
    assert left.status_code == 200
    assert left.json()["user_subscribed"] is False


def _new_cards(client: TestClient, headers: dict) -> set[str]:
    response = client.post(
        "/api/v1/lessons/generate",
        json={"filter_config": FILTER_CONFIG, "language": "en", "native_language": "en", "card_mode": "new"},
        headers=headers,
    )
    assert response.status_code == 200
    return {c["learning_lemma"]["translation"] for c in response.json()["concepts"]}


def test_lessons_start_no_new_card_of_a_premium_pack_for_a_free_user(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        learn_in(session, user.id)
        free_id = _pack(session, "A1.1 Vocab")
        premium_id = _pack(session, "A1.2 Vocab")
        _card(session, user.id, "FreeWord", free_id)
        _card(session, user.id, "PremiumWord", premium_id)
        _card(session, user.id, "InBoth", free_id, premium_id)
        _card(session, user.id, "NoPack")
        # Cards of a pack are in the dictionary of who follows it.
        for pack_id in (free_id, premium_id):
            session.add(UserTopic(user_id=user.id, topic_id=pack_id, subscribed=True))
        session.commit()

    words = _new_cards(client, headers)
    assert {"FreeWord", "InBoth", "NoPack"} <= words
    assert "PremiumWord" not in words

    _premium(user.id)
    assert "PremiumWord" in _new_cards(client, headers)


def test_drop_locked_keeps_order_and_spares_premium(client: TestClient, test_user):
    user, _ = test_user
    with Session(engine) as session:
        free_id = _pack(session, "A1.1 Vocab")
        premium_id = _pack(session, "C1.1 Vocab")
        a = _card(session, user.id, "a", premium_id)
        b = _card(session, user.id, "b", free_id)
        c = _card(session, user.id, "c")
        from app.models.models import User

        db_user = session.get(User, user.id)
        assert drop_locked(session, db_user, [c, a, b]) == [c, b]
    _premium(user.id)
    with Session(engine) as session:
        from app.models.models import User

        assert drop_locked(session, session.get(User, user.id), [c, a, b]) == [c, a, b]


def test_public_limits_name_the_free_packs(client: TestClient):
    assert client.get("/api/v1/config/limits").json()["free_vocab_packs"] == ["A1.1"]
    assert client.get("/api/v1/config/limits").json()["free_theory_levels"] == ["A1"]


PAIR = {"native_language": "nl", "learning_language": "en"}


def _pack_status(client: TestClient, headers: dict) -> tuple:
    body = client.get("/api/v1/lessons/pack-status", params=PAIR, headers=headers).json()
    return body["finished_pack"], body["next_pack"]


def test_pack_status_names_the_finished_pack_and_the_next(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "nl")
        free_id = _pack(session, "A1.1 Vocab")
        _pack(session, "A1.10 Vocab")
        _pack(session, "A1.2 Vocab")
        cards = [_card(session, user.id, term, free_id) for term in ("one", "two")]
        _card(session, user.id, "no Dutch", free_id)  # no lesson brings it: it does not count
        for card in cards:
            session.add(Lemma(concept_id=card, language_code="nl", description="x", status="active", source="test"))
        session.commit()
        assert _pack_status(client, headers) == (None, None)  # not followed
        session.add(UserTopic(user_id=user.id, topic_id=free_id, subscribed=True))
        session.commit()

        def start(card: int) -> None:
            lemma = session.exec(select(Lemma).where(Lemma.concept_id == card, Lemma.language_code == "en")).one()
            session.add(UserLemmaScript(
                user_id=user.id, lemma_id=lemma.id, script_id=ensure_script(session, "en"), leitner_bin=1,
            ))
            session.commit()

        start(cards[0])
        assert _pack_status(client, headers) == (None, "A1.2")
        body = client.get("/api/v1/lessons/pack-status", params=PAIR, headers=headers).json()
        assert (body["pack"], body["started_count"], body["card_count"]) == ("A1.1", 1, 2)
        start(cards[1])
        assert _pack_status(client, headers) == ("A1.1", "A1.2")
    _premium(user.id)
    assert _pack_status(client, headers) == (None, None)


def test_pack_preview_shows_the_first_cards_with_a_picture(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        dutch = ensure_script(session, "nl")
        _pack(session, "A1.1 Vocab")
        next_id, later_id = _pack(session, "A1.2 Vocab"), _pack(session, "B1.1 Vocab")

        def card(term: str, topic_id: int, position: int, *, image: bool = True, native: bool = True) -> None:
            concept_id = _card(session, user.id, term, topic_id)
            link = session.get(ConceptTopic, (concept_id, topic_id))
            assert link is not None
            link.position = position
            if image:
                session.add(ConceptImage(
                    concept_id=concept_id, model="gpt-5-mini", asset_path=f"/assets/{concept_id}.webp", mtime=1))
            if native:
                lemma = Lemma(concept_id=concept_id, language_code="nl", description="x", status="active", source="test")
                session.add(lemma)
                session.commit()
                session.add(LemmaScript(lemma_id=lemma.id, script_id=dutch, text=f"{term} nl"))
            session.commit()

        for position, term in enumerate(["five", "four", "three", "two"]):
            card(term, next_id, 9 - position)
        card("no picture", next_id, 1, image=False)
        card("no Dutch", next_id, 2, native=False)
        card("later", later_id, 1)

    def preview(**params: str) -> tuple:
        response = client.get("/api/v1/lessons/pack-preview", params={**PAIR, **params}, headers=headers)
        assert response.status_code == 200, response.text
        body = response.json()
        assert all(card["image_url"] for card in body["cards"])
        return body["pack"], [(card["term"], card["translation"]) for card in body["cards"]]

    assert preview() == ("A1.2", [("Two", "Two nl"), ("Three", "Three nl"), ("Four", "Four nl")])
    assert preview(pack="b1.1") == ("B1.1", [("Later", "Later nl")])
    assert preview(pack="C2.9") == (None, [])
