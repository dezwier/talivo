"""Migration 249: every user follows the public History deck, and no other public sentences deck."""

import importlib.util
from pathlib import Path

from factories import make_topic, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import UserTopic

_PATH = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "249_follow_history_in_phrases.py"


def _migration():
    spec = importlib.util.spec_from_file_location("migration_249", _PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _follow(session: Session, user, topic) -> None:
    session.add(UserTopic(user_id=user.id, topic_id=topic.id, subscribed=True))
    session.commit()


def _followed(session: Session, user) -> set[int]:
    session.expire_all()
    rows = session.exec(
        select(UserTopic.topic_id).where(UserTopic.user_id == user.id, UserTopic.subscribed == True)  # noqa: E712
    ).all()
    return set(rows)


def test_everyone_follows_history_and_no_other_public_sentences_deck():
    with Session(engine) as session:
        admin = make_user(session, prefix="deckmaker")
        history = make_topic(session, owner=admin, name="History", visibility="public")
        movies = make_topic(session, owner=admin, name="Movies", visibility="public")
        words = make_topic(session, owner=admin, name="Kitchen words", word_type="words", visibility="public")
        fan = make_user(session, prefix="fan")
        newcomer = make_user(session, prefix="newcomer")
        own = make_topic(session, owner=fan, name="My sentences")
        _follow(session, fan, movies)
        _follow(session, fan, words)

        _migration().follow_history_only(session.connection())
        session.commit()

        assert history.id in _followed(session, newcomer), "a user with no link to it follows it"
        fan_follows = _followed(session, fan)
        assert history.id in fan_follows
        assert movies.id not in fan_follows, "other public sentences decks are unfollowed"
        assert words.id in fan_follows, "words decks are left alone"
        owner_link = session.get(UserTopic, (fan.id, own.id))
        assert owner_link is not None and owner_link.owner, "a user's own deck stays theirs"
        assert session.get(UserTopic, (admin.id, movies.id)).owner, "the maker still owns the other deck"


def test_a_user_who_had_unfollowed_history_follows_it_again_and_the_run_repeats_cleanly():
    with Session(engine) as session:
        admin = make_user(session, prefix="deckmaker2")
        history = make_topic(session, owner=admin, name=" history ", visibility="public")
        user = make_user(session, prefix="lapsed")
        session.add(UserTopic(user_id=user.id, topic_id=history.id, subscribed=False, liked=True))
        session.commit()

        _migration().follow_history_only(session.connection())
        _migration().follow_history_only(session.connection())
        session.commit()

        link = session.get(UserTopic, (user.id, history.id))
        session.refresh(link)
        assert link.subscribed and link.liked


def test_a_private_or_words_deck_named_history_is_not_the_one():
    with Session(engine) as session:
        user = make_user(session, prefix="namesake")
        private = make_topic(session, owner=user, name="History")
        words = make_topic(session, owner=user, name="History", word_type="words", visibility="public")
        other = make_user(session, prefix="bystander")

        _migration().follow_history_only(session.connection())
        session.commit()

        assert not {private.id, words.id} & _followed(session, other)
