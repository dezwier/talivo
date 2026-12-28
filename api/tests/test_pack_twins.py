"""No word twice in the vocab packs: the twin rule and the edits it refuses."""

import pytest
from factories import ensure_script, make_admin
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.lemma import Lemma
from app.models.lemma_script import LemmaScript
from app.models.topic import Topic
from app.services.admin_concept_service import update_concept_admin
from app.services.concept_service.crud import update_concept_logic
from app.services.concept_service.pack_twins import PackTwinError, is_twin, term_key

# Translations as production has them (part of each card's languages).
FIRST_DETERMINER = {"lt": {"pirmas"}, "nl": {"eerste"}, "de": {"erste"}, "fr": {"premier"}, "it": {"primo"}}
FIRST_NUMBER = {"lt": {"pirmas"}, "nl": {"eerste"}, "de": {"erste"}, "fr": {"premier"}, "it": {"primo"}}
FIRST_ADVERB = {"lt": {"pirmiausia"}, "nl": {"eerst"}, "de": {"zuerst"}, "fr": {"d'abord"}, "it": {"prima"}}
STOP_MOVING = {"lt": {"sustoti"}, "nl": {"stoppen"}, "de": {"anhalten"}, "jp": {"tomeru"}, "no": {"stoppe"},
               "tr": {"durmak"}}
STOP_DOING = {"lt": {"sustoti"}, "nl": {"stoppen"}, "de": {"aufhören"}, "jp": {"yameru"}, "no": {"slutte"},
              "tr": {"bırakmak"}}


def test_same_word_same_translations_is_a_twin_whatever_the_word_type():
    assert is_twin("determiner", FIRST_DETERMINER, "number", FIRST_NUMBER)


def test_same_word_other_translations_is_another_word():
    assert not is_twin("adverb", FIRST_ADVERB, "determiner", FIRST_DETERMINER)
    assert not is_twin("verb", STOP_MOVING, "verb", STOP_DOING)  # two of six alike


def test_english_does_not_count_and_too_few_languages_fall_back_to_the_word_type():
    few = {"en": {"again"}, "lt": {"vėl"}}
    assert is_twin("adverb", few, "adverb", {"en": {"again"}, "lt": {"vėl"}, "nl": {"opnieuw"}})
    assert not is_twin("noun", few, "verb", {"lt": {"vėl"}})
    assert is_twin("noun", {}, "noun", {})


def test_the_same_word_however_typed():
    assert term_key("o’clock") == term_key("o'clock") == term_key(" O'Clock ")
    assert term_key("line-up") == term_key("line up")
    assert term_key("realise") == term_key("realize") and term_key("memorise") == term_key("memorize")
    assert term_key("wise") == "wise"
    assert term_key("first") != term_key("firstly")


def test_a_curly_apostrophe_does_not_hide_a_twin():
    with Session(engine) as session:
        admin, _ = make_admin(session)
        a1_3 = _pack(session, "A1.3 Vocab")
        _card(session, "o’clock", "adverb", {}, a1_3)
        straight = _card(session, "o'clock", "adverb", {})
        with pytest.raises(PackTwinError, match="o’clock"):
            _edit(session, admin.id, straight, cefr="A1")


def _pack(session: Session, name: str) -> Topic:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.flush()
    return topic


def _card(session: Session, term: str, word_type: str, forms: dict[str, str], topic: Topic | None = None,
          *, position: int = 1) -> Concept:
    concept = Concept(term=term, word_type=word_type, cefr="A1" if topic else None, kind="words")
    session.add(concept)
    session.flush()
    for language, text in forms.items():
        ensure_script(session, language, script_id=1)
        lemma = Lemma(concept_id=concept.id, language_code=language, status="active", source="test")
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=1, text=text))
    if topic is not None:
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id, position=position))
    session.commit()
    return concept


def _edit(session: Session, admin_id: int, concept: Concept, **changes) -> None:
    values = {
        "term": concept.term, "description": None, "example_sentence": None, "cefr": concept.cefr,
        "word_type": concept.word_type, "attribution": None, "topic_ids": None,
    }
    values.update(changes)
    update_concept_admin(session, concept_id=concept.id, admin_user_id=admin_id, **values)


def _packs_of(session: Session, concept_id: int) -> set[int]:
    return {int(t) for t in session.exec(select(ConceptTopic.topic_id).where(ConceptTopic.concept_id == concept_id))}


PIRMAS = {"lt": "pirmas", "nl": "eerste", "de": "erste"}


def test_a_card_does_not_join_a_pack_that_has_its_twin():
    with Session(engine) as session:
        admin, _ = make_admin(session)
        a1_3 = _pack(session, "A1.3 Vocab")
        _card(session, "first", "determiner", PIRMAS, a1_3)
        number = _card(session, "first", "number", PIRMAS)
        adverb = _card(session, "first", "adverb", {"lt": "pirmiausia", "nl": "eerst", "de": "zuerst"})

        with pytest.raises(PackTwinError, match="already in A1.3 Vocab"):
            _edit(session, admin.id, number, cefr="A1")
        session.expire_all()
        assert _packs_of(session, number.id) == set()  # nothing kept of the refused edit

        _edit(session, admin.id, adverb, cefr="A1")  # another word: it joins
        assert _packs_of(session, adverb.id) == {a1_3.id}


def test_a_pack_card_does_not_take_the_word_of_its_twin_but_other_edits_pass():
    with Session(engine) as session:
        admin, _ = make_admin(session)
        a1_2, a1_3 = _pack(session, "A1.2 Vocab"), _pack(session, "A1.3 Vocab")
        _card(session, "day", "noun", {"lt": "diena"}, a1_2)
        older_twin = _card(session, "day", "noun", {"lt": "diena"}, a1_3)  # made before the rule
        night = _card(session, "night", "noun", {"lt": "naktis"}, a1_3, position=2)

        _edit(session, admin.id, older_twin, description="Daylight hours")  # an old twin can be edited
        with pytest.raises(PackTwinError):
            _edit(session, admin.id, night, term="day")  # the old lemmas no longer count: same type
        session.expire_all()
        assert session.get(Concept, night.id).term == "night"


def test_a_save_that_names_another_pack_of_the_level_leaves_the_card_in_its_pack():
    """The dictionary shows a card in the pack its learning language puts it in, and a save sends
    that pack back: it is not a move, also when the card has a twin in another level."""
    with Session(engine) as session:
        admin, _ = make_admin(session)
        a1_3, a1_4, b1_5 = _pack(session, "A1.3 Vocab"), _pack(session, "A1.4 Vocab"), _pack(session, "B1.5 Vocab")
        heavy = _card(session, "heavy", "adjective", {"lt": "sunkus"}, a1_4, position=45)
        _card(session, "heavy", "adjective", {}, b1_5)  # an older twin in another level
        deck = Topic(name="Mine", visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
        session.add(deck)
        session.commit()

        update_concept_logic(session, heavy.id, admin.id, term="heavy", topic_ids=[a1_3.id, deck.id])

        session.expire_all()
        assert _packs_of(session, heavy.id) == {a1_4.id, deck.id}
        link = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == heavy.id, ConceptTopic.topic_id == a1_4.id)
        ).one()
        assert link.position == 45
        assert session.get(Concept, heavy.id).cefr == "A1"

        update_concept_logic(session, heavy.id, admin.id, topic_ids=[deck.id])  # no pack named: it leaves
        session.expire_all()
        assert _packs_of(session, heavy.id) == {deck.id}
