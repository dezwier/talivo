"""The one-off vocab order script: packs stay full, cards get their place, nothing is guessed."""

import importlib.util
import sys
from pathlib import Path

from factories import make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic

_PATH = Path(__file__).resolve().parents[1] / "scripts" / "vocab_order" / "apply_vocab_order.py"
_spec = importlib.util.spec_from_file_location("apply_vocab_order", _PATH)
script = importlib.util.module_from_spec(_spec)
sys.modules[_spec.name] = script  # dataclasses look the module up by name
_spec.loader.exec_module(script)


def _pack(session: Session, name: str, user_id: int, terms: list[str]) -> dict[str, int]:
    topic = Topic(name=f"{name} Vocab", visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.flush()
    ids = {}
    for term in terms:
        concept = Concept(user_id=user_id, term=term, cefr=name[:2])
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        ids[term] = int(concept.id)
    session.flush()
    return ids


def _row(pack: str, group: str, card_id, term: str) -> dict[str, str]:
    return {"pack": pack, "group": group, "id": str(card_id), "term": term}


def _places(session: Session, pack: str) -> list[tuple[str, int, str]]:
    topic = session.exec(select(Topic).where(Topic.name == f"{pack} Vocab")).one()
    rows = session.exec(
        select(Concept.term, ConceptTopic.position, ConceptTopic.group_name)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .where(ConceptTopic.topic_id == topic.id)
        .order_by(ConceptTopic.position)
    ).all()
    return [(term, position, group) for term, position, group in rows]


def test_a_swap_keeps_both_packs_full_and_numbers_the_cards_in_list_order():
    with Session(engine) as session:
        user = make_user(session, prefix="order")
        a = _pack(session, "A1.1", user.id, ["I", "have aux", "go"])
        b = _pack(session, "A1.2", user.id, ["have", "who", "long"])
        order = [
            _row("A1.1", "first words", a["I"], "I"),
            _row("A1.1", "first words", b["have"], "have"),
            _row("A1.1", "first words", a["go"], "go"),
            _row("A1.2", "grammar", a["have aux"], "have aux"),
            _row("A1.2", "questions", b["who"], "who"),
            _row("A1.2", "sizes", b["long"], "long"),
        ]

        plan = script.plan_changes(session, order, deletes=[], new_cards={}, pack_size=3)
        assert plan.errors == []
        assert plan.pack_sizes == {"A1.1": 3, "A1.2": 3}
        script.apply_plan(session, plan)
        session.flush()

        assert _places(session, "A1.1") == [
            ("I", 1, "first words"), ("have", 2, "first words"), ("go", 3, "first words"),
        ]
        assert _places(session, "A1.2") == [
            ("have aux", 1, "grammar"), ("who", 2, "questions"), ("long", 3, "sizes"),
        ]


def test_a_delete_without_a_fill_in_is_refused():
    with Session(engine) as session:
        user = make_user(session, prefix="orderdel")
        a = _pack(session, "A1.1", user.id, ["I", "have aux", "go"])
        order = [_row("A1.1", "first words", a["I"], "I"), _row("A1.1", "first words", a["go"], "go")]
        deletes = [{"id": str(a["have aux"]), "term": "have aux", "reason": "grammar only"}]

        plan = script.plan_changes(session, order, deletes=deletes, new_cards={}, pack_size=3)

        assert plan.pack_sizes == {"A1.1": 2}
        assert any("A1.1 has 2 cards, not 3" in error for error in plan.errors)


def test_a_new_card_fills_the_slot_of_a_deleted_one():
    with Session(engine) as session:
        user = make_user(session, prefix="ordernew")
        a = _pack(session, "A1.1", user.id, ["I", "have aux", "go"])
        order = [
            _row("A1.1", "first words", a["I"], "I"),
            _row("A1.1", "first words", "new", "it"),
            _row("A1.1", "first words", a["go"], "go"),
        ]
        deletes = [{"id": str(a["have aux"]), "term": "have aux", "reason": "grammar only"}]
        new_cards = {"it": {"term": "it", "type": "pronoun", "meaning": "a thing already mentioned", "example": "It is on the table."}}

        plan = script.plan_changes(session, order, deletes=deletes, new_cards=new_cards, pack_size=3)
        assert plan.errors == []
        script.apply_plan(session, plan)
        session.flush()

        assert [(t, p) for t, p, _ in _places(session, "A1.1")] == [("I", 1), ("it", 2), ("go", 3)]
        created = session.exec(select(Concept).where(Concept.term == "it")).one()
        assert (created.cefr, created.word_type, created.user_id) == ("A1", "pronoun", user.id)
        assert session.get(Concept, a["have aux"]) is None


def test_a_card_whose_word_differs_from_the_list_is_refused():
    with Session(engine) as session:
        user = make_user(session, prefix="orderterm")
        a = _pack(session, "A1.1", user.id, ["I", "have", "go"])
        order = [
            _row("A1.1", "first words", a["I"], "I"),
            _row("A1.1", "first words", a["have"], "get"),
            _row("A1.1", "first words", a["go"], "go"),
        ]

        plan = script.plan_changes(session, order, deletes=[], new_cards={}, pack_size=3)

        assert any("is 'have' here, 'get' in the list" in error for error in plan.errors)


def test_a_pack_card_missing_from_the_list_lands_last_and_is_reported():
    with Session(engine) as session:
        user = make_user(session, prefix="orderstray")
        a = _pack(session, "A1.1", user.id, ["I", "go", "newcomer"])
        order = [_row("A1.1", "first words", a["go"], "go"), _row("A1.1", "first words", a["I"], "I")]

        plan = script.plan_changes(session, order, deletes=[], new_cards={}, pack_size=3)
        assert plan.errors == []
        assert any("newcomer" in line and "not in the list" in line for line in plan.lines)
        script.apply_plan(session, plan)
        session.flush()

        assert _places(session, "A1.1") == [("go", 1, "first words"), ("I", 2, "first words"), ("newcomer", 3, None)]


def test_a_second_run_changes_nothing_and_creates_no_second_card():
    with Session(engine) as session:
        user = make_user(session, prefix="orderagain")
        a = _pack(session, "A1.1", user.id, ["I", "have aux", "go"])
        order = [
            _row("A1.1", "first words", a["I"], "I"),
            _row("A1.1", "first words", "new", "it"),
            _row("A1.1", "first words", a["go"], "go"),
        ]
        deletes = [{"id": str(a["have aux"]), "term": "have aux", "reason": "grammar only"}]
        new_cards = {"it": {"term": "it", "type": "pronoun", "meaning": "a thing", "example": "It is here."}}
        script.apply_plan(session, script.plan_changes(session, order, deletes, new_cards, pack_size=3))
        session.flush()
        first = _places(session, "A1.1")

        again = script.plan_changes(session, order, deletes, new_cards, pack_size=3)
        assert again.errors == []
        assert any("'it'" in line and "already there" in line for line in again.lines)
        script.apply_plan(session, again)
        session.flush()

        assert _places(session, "A1.1") == first
        assert len(session.exec(select(Concept).where(Concept.term == "it")).all()) == 1


def test_a_private_deck_named_like_a_pack_is_left_alone():
    with Session(engine) as session:
        user = make_user(session, prefix="orderprivate")
        private = Topic(name="A1.1 Vocab", visibility=TopicVisibility.PRIVATE, word_type=TopicWordType.WORDS)
        session.add(private)
        session.flush()
        a = _pack(session, "A1.1", user.id, ["I", "go", "eat"])
        order = [_row("A1.1", "first words", a[t], t) for t in ("I", "go", "eat")]

        plan = script.plan_changes(session, order, deletes=[], new_cards={}, pack_size=3)

        assert plan.errors == []
        assert plan.topic_id_by_pack["A1.1"] != private.id


def test_two_public_decks_with_one_pack_name_are_refused():
    with Session(engine) as session:
        user = make_user(session, prefix="orderdup")
        a = _pack(session, "A1.1", user.id, ["I", "go", "eat"])
        _pack(session, "A1.1", user.id, [])
        order = [_row("A1.1", "first words", a[t], t) for t in ("I", "go", "eat")]

        plan = script.plan_changes(session, order, deletes=[], new_cards={}, pack_size=3)

        assert any("two decks are named 'A1.1 Vocab'" in error for error in plan.errors)


def test_only_cards_that_are_in_a_pack_can_be_listed_or_deleted():
    with Session(engine) as session:
        user = make_user(session, prefix="orderloose")
        a = _pack(session, "A1.1", user.id, ["I", "go", "eat"])
        loose = Concept(user_id=user.id, term="mine")
        session.add(loose)
        session.flush()
        order = [_row("A1.1", "g", a["I"], "I"), _row("A1.1", "g", a["go"], "go"), _row("A1.1", "g", loose.id, "mine")]
        deletes = [{"id": str(loose.id), "term": "mine", "reason": "x"}]

        listed = script.plan_changes(session, order, deletes=[], new_cards={}, pack_size=3)
        deleted = script.plan_changes(session, order[:2], deletes=deletes, new_cards={}, pack_size=3)

        assert any("mine (A1.1) is not in any pack now" in error for error in listed.errors)
        assert any("mine: not a pack card" in error for error in deleted.errors)


def test_new_cards_are_reported_as_needing_translations():
    with Session(engine) as session:
        user = make_user(session, prefix="ordernote")
        a = _pack(session, "A1.1", user.id, ["I", "go"])
        order = [_row("A1.1", "g", a["I"], "I"), _row("A1.1", "g", a["go"], "go"), _row("A1.1", "g", "new", "it")]
        new_cards = {"it": {"term": "it", "type": "pronoun", "meaning": "a thing", "example": "It is here."}}

        plan = script.plan_changes(session, order, deletes=[], new_cards=new_cards, pack_size=3)

        assert any("1 new cards have no translations yet" in line for line in plan.lines)


def test_an_edit_changes_a_cards_meaning_and_is_reported_once():
    with Session(engine) as session:
        user = make_user(session, prefix="orderedit")
        a = _pack(session, "A1.1", user.id, ["I", "you", "go"])
        order = [_row("A1.1", "g", a[t], t) for t in ("I", "you", "go")]
        edits = [{"id": str(a["you"]), "term": "you", "meaning": "the one person spoken to"}]

        plan = script.plan_changes(session, order, deletes=[], new_cards={}, pack_size=3, edits=edits)
        assert plan.errors == []
        assert any("new meaning" in line and "you" in line for line in plan.lines)
        script.apply_plan(session, plan)
        session.flush()
        assert session.get(Concept, a["you"]).description == "the one person spoken to"

        again = script.plan_changes(session, order, deletes=[], new_cards={}, pack_size=3, edits=edits)
        assert not any("new meaning" in line for line in again.lines)


def test_an_edit_of_a_card_with_another_word_is_refused():
    with Session(engine) as session:
        user = make_user(session, prefix="ordereditbad")
        a = _pack(session, "A1.1", user.id, ["I", "you", "go"])
        order = [_row("A1.1", "g", a[t], t) for t in ("I", "you", "go")]
        edits = [{"id": str(a["go"]), "term": "you", "meaning": "x"}]

        plan = script.plan_changes(session, order, deletes=[], new_cards={}, pack_size=3, edits=edits)

        assert any("edit" in error and "'go' here, 'you' in the list" in error for error in plan.errors)
