"""Migration 247: cat, slowly and short return to the positions a card save took them from."""

import importlib.util
from pathlib import Path

from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic

_PATH = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "247_cards_back_in_their_packs.py"
_spec = importlib.util.spec_from_file_location("migration_247", _PATH)
migration = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(migration)


def _pack(session: Session, name: str) -> int:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.flush()
    return int(topic.id)


def test_the_moved_cards_go_back_and_a_taken_position_is_left_alone():
    with Session(engine) as session:
        packs = {name: _pack(session, name) for name in ("A1.1 Vocab", "A1.5 Vocab", "A1.6 Vocab", "A1.10 Vocab")}
        for concept_id, *_ in migration.BACK:
            session.add(Concept(id=concept_id, term=f"word {concept_id}", cefr="A1"))
            session.flush()
            session.add(ConceptTopic(concept_id=concept_id, topic_id=packs["A1.5 Vocab"]))
        session.add(Concept(id=900_001, term="other", cefr="A1"))  # someone took short's position
        session.flush()
        session.add(ConceptTopic(concept_id=900_001, topic_id=packs["A1.10 Vocab"], position=9))
        session.commit()

        assert migration.load(session.connection()) == 2
        session.commit()
        session.expire_all()

        def link(concept_id: int) -> tuple[int, int | None, str | None]:
            row = session.exec(select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)).one()
            return int(row.topic_id), row.position, row.group_name

        assert link(50709) == (packs["A1.1 Vocab"], 91, "animals and things")
        assert link(53183) == (packs["A1.6 Vocab"], 21, "direction and movement")
        assert link(53155) == (packs["A1.5 Vocab"], None, None)

        assert migration.load(session.connection()) == 0  # a second run changes nothing
