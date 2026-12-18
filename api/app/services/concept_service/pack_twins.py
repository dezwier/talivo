"""No word twice in the vocab packs.

Two pack cards are twins when they have the same English word and say the same thing: the same
translation in at least 80% of the languages both have (English left out), whatever their word
type. So "first" the determiner and "first" the number (pirmas, eerste, erste) are twins, while
"stop" (moving: anhalten) and "stop" (doing: aufhören), or "time" (Zeit) and "time" (Uhrzeit),
are two words. Cards that share fewer than three translated languages cannot be told apart that
way: there the same word type makes them twins.

A card may not join a pack, or take a pack card's word, when a pack already has its twin.
"""

from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass
from typing import Iterable, Optional

from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.lemma import Lemma
from app.models.lemma_script import LemmaScript
from app.models.topic import Topic

from .cefr_topics import parse_cefr_vocab_topic_name

SAME_SHARE = 0.8  # share of the shared languages that must translate both cards alike
MIN_SHARED = 3  # fewer shared languages than this: the word type decides
_ENGLISH = frozenset({"en", "us"})  # the cards' own word, the same by definition

Forms = dict[str, set[str]]  # language code -> its forms of a card, lower case


class PackTwinError(ValueError):
    """A pack already has this card's twin."""


_SAME_MARKS = str.maketrans({"’": "'", "‘": "'", "ʼ": "'", "`": "'", "-": " ", "‐": " ", "–": " "})


def _z(word: str) -> str:
    return word[:-3] + "ize" if len(word) > 4 and word.endswith("ise") else word


def term_key(term: Optional[str]) -> str:
    """A word as the packs compare it: lower case, one space, o’clock = o'clock, line-up = line up,
    realise = realize."""
    return " ".join(_z(word) for word in (term or "").translate(_SAME_MARKS).lower().split())


def is_twin(type_a: Optional[str], forms_a: Forms, type_b: Optional[str], forms_b: Forms) -> bool:
    """Two cards of the same English word: do they say the same thing?"""
    shared = [lang for lang in forms_a if lang in forms_b and lang not in _ENGLISH]
    if len(shared) < MIN_SHARED:
        return (type_a or "").strip().lower() == (type_b or "").strip().lower()
    alike = sum(1 for lang in shared if forms_a[lang] & forms_b[lang])
    return alike >= SAME_SHARE * len(shared)


def card_forms(session: Session, concept_ids: Iterable[int]) -> dict[int, Forms]:
    """Each card's translations: language code -> its forms (every script), lower case."""
    ids = sorted({int(concept_id) for concept_id in concept_ids})
    forms: dict[int, Forms] = defaultdict(lambda: defaultdict(set))
    if not ids:
        return forms
    rows = session.exec(
        select(Lemma.concept_id, Lemma.language_code, LemmaScript.text)
        .join(LemmaScript, LemmaScript.lemma_id == Lemma.id)
        .where(Lemma.concept_id.in_(ids))  # type: ignore[attr-defined]
    ).all()
    for concept_id, language, text in rows:
        if text and text.strip():
            forms[int(concept_id)][language].add(text.strip().lower())
    return forms


def _pack_topics(session: Session) -> dict[int, str]:
    """Public CEFR vocab decks (packs and band decks): id -> name."""
    topics = session.exec(select(Topic).where(Topic.visibility == TopicVisibility.PUBLIC)).all()
    return {
        int(topic.id): topic.name
        for topic in topics
        if topic.id is not None and parse_cefr_vocab_topic_name(topic.name)
    }


def card_packs(session: Session, concept_id: int, packs: Optional[dict[int, str]] = None) -> set[int]:
    packs = _pack_topics(session) if packs is None else packs
    links = session.exec(select(ConceptTopic.topic_id).where(ConceptTopic.concept_id == concept_id)).all()
    return {int(topic_id) for topic_id in links if int(topic_id) in packs}


@dataclass(frozen=True)
class PackState:
    """A card's word and packs, taken before an edit."""

    term: str
    packs: frozenset[int]


def pack_state(session: Session, concept: Concept) -> PackState:
    packs = card_packs(session, int(concept.id)) if concept.id is not None else set()
    return PackState(term=term_key(concept.term), packs=frozenset(packs))


def pack_twin(session: Session, concept: Concept, *, translations_known: bool = True) -> Optional[tuple[Concept, str]]:
    """A card of a pack that is ``concept``'s twin, with its pack's name; None when there is none.
    ``translations_known`` False (the word just changed, its lemmas are the old word's): only the
    word type tells."""
    packs = _pack_topics(session)
    key = term_key(concept.term)
    if not key or not packs:
        return None
    words = session.exec(
        select(Concept.id, Concept.term)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .where(ConceptTopic.topic_id.in_(list(packs)))  # type: ignore[attr-defined]
    ).all()
    same = sorted({int(cid) for cid, term in words if term_key(term) == key and cid != concept.id})
    if not same:
        return None
    rows = session.exec(
        select(Concept, ConceptTopic.topic_id)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .where(ConceptTopic.topic_id.in_(list(packs)))  # type: ignore[attr-defined]
        .where(Concept.id.in_(same))  # type: ignore[attr-defined]
        .order_by(Concept.id)
    ).all()
    if not rows:
        return None
    forms = card_forms(session, [int(concept.id)] + [int(other.id) for other, _ in rows]) if concept.id else {}
    own = forms.get(int(concept.id), {}) if concept.id and translations_known else {}
    for other, topic_id in rows:
        if is_twin(concept.word_type, own, other.word_type, forms.get(int(other.id), {})):
            return other, packs[int(topic_id)]
    return None


def check_pack_twin(session: Session, concept: Concept, before: PackState) -> None:
    """Refuse an edit that puts a card in a pack, or gives a pack card its word, when a pack
    already has its twin. Other edits pass, also of cards that had a twin before."""
    session.flush()
    now = card_packs(session, int(concept.id))
    if not now:
        return
    word_changed = term_key(concept.term) != before.term
    if not word_changed and not (now - before.packs):
        return
    twin = pack_twin(session, concept, translations_known=not word_changed)
    if twin is None:
        return
    other, pack = twin
    raise PackTwinError(
        f'"{other.term}" ({other.word_type or "word"}) is already in {pack} (card {other.id}): '
        "a pack holds each word once"
    )
