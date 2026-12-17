"""Migration 214: A1.1 opens with the words you need first; 29 cards change pack, each keeps 100."""

import importlib.util
from pathlib import Path

from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic

_PATH = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "214_essential_first_words.py"
_spec = importlib.util.spec_from_file_location("migration_214", _PATH)
migration = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(migration)

_FILLER = 900_000  # ids of the cards the migration does not name


def _pack(session: Session, name: str, cards: list[tuple[int, str]]) -> None:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS, icon="📦")
    session.add(topic)
    session.flush()
    for position, (concept_id, group) in enumerate(cards, start=1):
        session.add(Concept(id=concept_id, term=f"card {concept_id}", cefr="A1"))
        session.flush()
        session.add(ConceptTopic(concept_id=concept_id, topic_id=topic.id, position=position, group_name=group))


def _fill(cards: dict[int, tuple[int, str]], start: int) -> list[tuple[int, str]]:
    """100 cards: the given ones at their positions, fillers elsewhere."""
    return [cards.get(position, (start + position, "filler")) for position in range(1, 101)]


def _old_packs(session: Session) -> None:
    _pack(session, "A1.1 Vocab", migration.OLD_A1_1)
    _pack(session, "A1.2 Vocab", _fill({pos: (cid, group) for cid, pos, group in migration.FROM_A1_2}, _FILLER))
    swaps = {pack: (out_id, group) for pack, out_id, group, _ in migration.SWAPS if pack == "A1.3"}
    _pack(session, "A1.3 Vocab", _fill({1: swaps["A1.3"]}, _FILLER + 1000))
    thirsty, toilet = [(out_id, group) for pack, out_id, group, _ in migration.SWAPS if pack == "A1.4"]
    _pack(session, "A1.4 Vocab", _fill({30: thirsty, 8: toilet}, _FILLER + 2000))
    session.commit()


def _cards(session: Session, name: str) -> list[tuple[int, int, str]]:
    topic = session.exec(select(Topic).where(Topic.name == name)).one()
    rows = session.exec(
        select(ConceptTopic.position, ConceptTopic.concept_id, ConceptTopic.group_name)
        .where(ConceptTopic.topic_id == topic.id)
        .order_by(ConceptTopic.position)
    ).all()
    return [tuple(row) for row in rows]


def _snapshot(session: Session) -> dict[str, list]:
    session.expire_all()
    return {pack: _cards(session, f"{pack} Vocab") for pack in ("A1.1", "A1.2", "A1.3", "A1.4")}


def test_the_lists_cover_the_old_first_pack_once():
    old = [concept_id for concept_id, _ in migration.OLD_A1_1]
    new = [concept_id for concept_id, _ in migration.NEW_A1_1]
    swapped_in = [in_id for *_, in_id in migration.SWAPS]
    from_elsewhere = [cid for cid, *_ in migration.FROM_A1_2] + [out_id for _, out_id, _, _ in migration.SWAPS]
    assert len(new) == len(set(new)) == 100
    assert sorted([c for c in new if c in old] + migration.A1_2_FRONT + swapped_in) == sorted(old)
    assert sorted(c for c in new if c not in old) == sorted(from_elsewhere)
    assert len(migration.A1_2_FRONT) == len(migration.FROM_A1_2) == 27


def test_water_comes_first_and_cat_and_dog_close_the_pack_and_downgrade_restores_all():
    with Session(engine) as session:
        _old_packs(session)
        before = _snapshot(session)

        assert migration.reorder(session.connection())
        session.commit()
        after = _snapshot(session)

        assert all([p for p, _, _ in cards] == list(range(1, 101)) for cards in after.values())
        assert [(cid, group) for _, cid, group in after["A1.1"]] == migration.NEW_A1_1
        assert after["A1.1"][0][1] == 50711  # water
        assert [cid for _, cid, _ in after["A1.1"][90:92]] == [50709, 50710]  # cat, dog
        # A1.2 opens with the cards A1.1 gave up, then its own in their old order.
        assert [cid for _, cid, _ in after["A1.2"][:27]] == migration.A1_2_FRONT
        moved = {cid for cid, *_ in migration.FROM_A1_2}
        assert [cid for _, cid, _ in after["A1.2"][27:]] == [cid for _, cid, _ in before["A1.2"] if cid not in moved]
        # One for one: kitchen and wash take the slots of thirsty and the toilet, "how" swaps senses.
        assert after["A1.4"][29][1] == 50770 and after["A1.4"][7][1] == 52158
        assert after["A1.3"][0][1] == 51639

        # Running it again changes nothing.
        assert not migration.reorder(session.connection())

        assert migration.restore(session.connection())
        session.commit()
        assert _snapshot(session) == before


def test_packs_that_are_not_as_expected_are_left_alone():
    with Session(engine) as session:
        _pack(session, "A1.1 Vocab", [(_FILLER + n, "filler") for n in range(1, 101)])
        session.commit()
        before = _snapshot_one(session)
        assert not migration.reorder(session.connection())
        assert not migration.restore(session.connection())
        assert _snapshot_one(session) == before


def _snapshot_one(session: Session) -> list:
    session.expire_all()
    return _cards(session, "A1.1 Vocab")
