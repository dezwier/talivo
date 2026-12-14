"""Migration 198: every vocab pack of 200 becomes two of 100, cut between topic groups."""

import importlib.util
from pathlib import Path

from factories import make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.models.user_topic import UserTopic

_PATH = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "198_vocab_packs_of_100.py"
_spec = importlib.util.spec_from_file_location("migration_198", _PATH)
migration = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(migration)


def _pack(session: Session, user_id: int, name: str, groups: list[tuple[str, list[str]]]) -> Topic:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS, icon="📦")
    session.add(topic)
    session.flush()
    position = 0
    for group, terms in groups:
        for term in terms:
            position += 1
            concept = Concept(user_id=user_id, term=term, cefr=name[:2])
            session.add(concept)
            session.flush()
            session.add(
                ConceptTopic(concept_id=concept.id, topic_id=topic.id, position=position, group_name=group)
            )
    return topic


def _words(session: Session, name: str) -> list[tuple[int, str, str]]:
    topic = session.exec(select(Topic).where(Topic.name == name)).one()
    rows = session.exec(
        select(ConceptTopic.position, Concept.term, ConceptTopic.group_name)
        .join(Concept, Concept.id == ConceptTopic.concept_id)
        .where(ConceptTopic.topic_id == topic.id)
        .order_by(ConceptTopic.position)
    ).all()
    return [tuple(row) for row in rows]


def _fill(group: str, count: int) -> tuple[str, list[str]]:
    return group, [f"{group} {n}" for n in range(1, count + 1)]


def test_no_pack_lists_a_group_twice():
    for pack, groups in migration._GROUP_ORDER.items():
        assert len(groups) == len(set(groups)), pack


def test_a_pack_becomes_two_of_100_cut_between_groups_and_followers_keep_every_card():
    with Session(engine) as session:
        user = make_user(session, prefix="split")
        # A1.3's groups in the old order; the new order puts clothes before food and weather after.
        old = _pack(session, user.id, "A1.3 Vocab", [
            _fill("money and payment", 9), _fill("shops and shopping", 12), _fill("daily routine", 6),
            _fill("transport and vehicles", 13), _fill("food", 28), _fill("weather", 9),
            _fill("clothes and accessories", 20), _fill("direction and movement", 27),
            _fill("illness and medicine", 8), _fill("possession and giving", 5),
            _fill("months and seasons", 16), _fill("quality and evaluation", 22),
            _fill("plants and gardens", 5), _fill("opinions and arguments", 2), _fill("other", 5),
            _fill("eating out", 5), _fill("decisions and plans", 7), _fill("position and place", 1),
        ])
        later = _pack(session, user.id, "A1.4 Vocab", [_fill("position and place", 3)])
        session.add(UserTopic(user_id=user.id, topic_id=old.id, subscribed=True, liked=True))
        session.commit()
        old_id, later_id = old.id, later.id

        migration.split_packs(session.connection())
        session.commit()
        session.expire_all()

        first, second = _words(session, "A1.5 Vocab"), _words(session, "A1.6 Vocab")
        assert [p for p, _, _ in first] == list(range(1, 101))
        assert [p for p, _, _ in second] == list(range(1, 101))
        assert first[0][1] == "money and payment 1"
        assert {g for _, _, g in first} == {
            "money and payment", "shops and shopping", "clothes and accessories", "possession and giving",
            "food", "eating out", "daily routine", "illness and medicine", "decisions and plans",
        }
        assert second[-1][1] == "position and place 1"
        # A group keeps its inner order.
        assert [t for _, t, g in first if g == "food"] == [f"food {n}" for n in range(1, 29)]

        assert session.get(Topic, old_id).name == "A1.5 Vocab"
        assert session.get(Topic, later_id).name == "A1.7 Vocab"  # 3 cards: no second half
        new = session.exec(select(Topic).where(Topic.name == "A1.6 Vocab")).one()
        assert (new.icon, new.visibility, new.word_type) == ("📦", TopicVisibility.PUBLIC, TopicWordType.WORDS)
        follow = session.exec(select(UserTopic).where(UserTopic.topic_id == new.id)).one()
        assert (follow.user_id, follow.subscribed, follow.liked, follow.owner) == (user.id, True, True, False)

        migration.join_packs(session.connection())
        session.commit()
        session.expire_all()
        assert session.get(Topic, old_id).name == "A1.3 Vocab"
        assert session.get(Topic, later_id).name == "A1.4 Vocab"
        assert [p for p, _, _ in _words(session, "A1.3 Vocab")] == list(range(1, 201))
        assert session.exec(select(Topic).where(Topic.name == "A1.6 Vocab")).first() is None


def test_the_first_pack_opens_with_cat_and_dog_and_unknown_groups_come_last():
    with Session(engine) as session:
        user = make_user(session, prefix="catdog")
        _pack(session, user.id, "A1.1 Vocab", [
            ("food and drink", ["water", "bread"]),
            ("animals and things", ["dog", "cat", "book"]),
            ("a group added later", ["zebra"]),
            _fill("describing", 110),
        ])
        session.commit()

        migration.split_packs(session.connection())
        session.commit()

        first, second = _words(session, "A1.1 Vocab"), _words(session, "A1.2 Vocab")
        assert [t for _, t, _ in first[:5]] == ["cat", "dog", "book", "water", "bread"]
        assert len(first) == 100 and len(second) == 16
        # The group that runs across the cut goes on in the next pack; the unknown one is last.
        assert second[0][1] == "describing 96"
        assert second[-1][1] == "zebra"


def test_everyone_but_the_admins_follows_only_the_first_pack():
    from factories import make_admin

    spec = importlib.util.spec_from_file_location("migration_199", _PATH.with_name("199_everyone_follows_a1_1.py"))
    migration_199 = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration_199)

    def followed(session: Session, user_id: int) -> set[int]:
        rows = session.exec(
            select(UserTopic).where(UserTopic.user_id == user_id, UserTopic.subscribed == True)  # noqa: E712
        ).all()
        return {int(row.topic_id) for row in rows}

    with Session(engine) as session:
        admin, _ = make_admin(session, prefix="packadmin")
        learner = make_user(session, prefix="packlearner")
        newcomer = make_user(session, prefix="packnew")
        first = _pack(session, admin.id, "A1.1 Vocab", [])
        second = _pack(session, admin.id, "A1.2 Vocab", [])
        later = _pack(session, admin.id, "B1.4 Vocab", [])
        own = Topic(name="My deck", visibility=TopicVisibility.PRIVATE, word_type=TopicWordType.WORDS)
        session.add(own)
        session.flush()
        for user in (admin, learner):
            session.add(UserTopic(user_id=user.id, topic_id=second.id, subscribed=True))
            session.add(UserTopic(user_id=user.id, topic_id=later.id, subscribed=True, liked=True))
        session.add(UserTopic(user_id=learner.id, topic_id=own.id, subscribed=True, owner=True))
        session.commit()
        ids = (first.id, second.id, later.id, own.id)

        migration_199.follow_only_the_first_pack(session.connection())
        session.commit()
        session.expire_all()

        assert followed(session, learner.id) == {ids[0], ids[3]}
        assert followed(session, newcomer.id) == {ids[0]}
        assert followed(session, admin.id) == {ids[1], ids[2]}
        kept = session.exec(
            select(UserTopic).where(UserTopic.user_id == learner.id, UserTopic.topic_id == ids[2])
        ).one()
        assert kept.liked is True
