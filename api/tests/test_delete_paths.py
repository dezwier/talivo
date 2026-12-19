"""Deletes that used to fail or leave rows behind: a lemma with text, an account with exercises
on deleted cards, a topic with notifications."""
from datetime import datetime

from factories import bearer, learn_in, make_card, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    Concept,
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


def test_data_reset_keeps_cards_others_use_and_deletes_the_rest(client: TestClient):
    with Session(engine) as session:
        maker = make_user(session, prefix="reset_maker")
        friend = make_user(session, prefix="reset_friend")
        learn_in(session, maker.id)
        learn_in(session, friend.id)
        alone = make_card(session, user_id=maker.id, term="mine_alone")
        learned = make_card(session, user_id=maker.id, term="friend_learns")
        in_deck = make_card(session, user_id=maker.id, term="in_followed_deck")
        alone_c, learned_c, deck_c = (
            session.get(Lemma, c.lemma_id).concept_id for c in (alone, learned, in_deck)
        )
        # The friend learns one card, and follows a deck holding another.
        session.add(UserLemmaScript(
            user_id=friend.id, lemma_id=learned.lemma_id, script_id=1, leitner_bin=2,
        ))
        followed = Topic(name="Followed")
        private = Topic(name="Private")
        session.add_all([followed, private])
        session.flush()
        session.add_all([
            UserTopic(user_id=maker.id, topic_id=followed.id, owner=True),
            UserTopic(user_id=friend.id, topic_id=followed.id, subscribed=True),
            UserTopic(user_id=maker.id, topic_id=private.id, owner=True),
            ConceptTopic(concept_id=deck_c, topic_id=followed.id),
        ])
        session.commit()
        maker_id, friend_id = maker.id, friend.id
        followed_id, private_id = followed.id, private.id
        learned_lemma_id = learned.lemma_id

    with Session(engine) as session:
        delete_all_user_data_keep_account(session, maker_id)

    with Session(engine) as session:
        assert session.get(Concept, alone_c) is None
        for kept in (learned_c, deck_c):
            concept = session.get(Concept, kept)
            assert concept is not None and concept.user_id is None
        # The friend's progress and deck stay; the maker's own private deck goes.
        friend_rows = session.exec(select(UserLemmaScript).where(UserLemmaScript.user_id == friend_id)).all()
        assert [r.lemma_id for r in friend_rows] == [learned_lemma_id]
        assert session.get(Topic, followed_id) is not None
        assert session.get(Topic, private_id) is None
        assert session.exec(select(UserTopic).where(UserTopic.user_id == maker_id)).all() == []


def test_deleting_a_deck_with_its_cards_keeps_cards_others_need(client: TestClient):
    with Session(engine) as session:
        owner = make_user(session, prefix="deck_owner")
        other = make_user(session, prefix="deck_other")
        learn_in(session, owner.id)
        learn_in(session, other.id)
        only_here = make_card(session, user_id=owner.id, term="only_here")
        also_elsewhere = make_card(session, user_id=owner.id, term="also_elsewhere")
        learned = make_card(session, user_id=owner.id, term="learned_by_other")
        not_mine = make_card(session, user_id=other.id, term="not_mine")
        ids = {
            name: session.get(Lemma, c.lemma_id).concept_id
            for name, c in (("only", only_here), ("elsewhere", also_elsewhere),
                            ("learned", learned), ("not_mine", not_mine))
        }
        session.add(UserLemmaScript(user_id=other.id, lemma_id=learned.lemma_id, script_id=1, leitner_bin=1))
        deck, second = Topic(name="Food"), Topic(name="Fruit")
        session.add_all([deck, second])
        session.flush()
        session.add(UserTopic(user_id=owner.id, topic_id=deck.id, owner=True))
        session.add(UserTopic(user_id=owner.id, topic_id=second.id, owner=True))
        for cid in ids.values():
            session.add(ConceptTopic(concept_id=cid, topic_id=deck.id))
        session.add(ConceptTopic(concept_id=ids["elsewhere"], topic_id=second.id))
        session.commit()
        owner_id, deck_id = owner.id, deck.id

    response = client.delete(f"/api/v1/topics/{deck_id}?delete_cards=true", headers=bearer(owner_id))
    assert response.status_code in (200, 204), response.text

    with Session(engine) as session:
        assert session.get(Topic, deck_id) is None
        assert session.get(Concept, ids["only"]) is None
        for kept in ("elsewhere", "learned", "not_mine"):
            assert session.get(Concept, ids[kept]) is not None, kept
