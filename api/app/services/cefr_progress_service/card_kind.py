"""Word vs sentence classification for a single lemma (mirrors the cards filter)."""

from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import LemmaEntryKind, TopicWordType
from app.models.lemma import Lemma
from app.models.topic import Topic

_WORD_ENTRY_KINDS = {LemmaEntryKind.WORD, LemmaEntryKind.PHRASE, "word", "phrase"}


def lemma_is_word_card(session: Session, lemma: Lemma) -> bool:
    """True when this lemma's concept is a word/phrase card, not a sentence."""
    kind = lemma.entry_kind
    kind_val = kind.value if isinstance(kind, LemmaEntryKind) else kind
    if kind_val in _WORD_ENTRY_KINDS or kind in _WORD_ENTRY_KINDS:
        return True
    concept = session.get(Concept, lemma.concept_id)
    if concept is not None and str(concept.word_type or "").strip():
        return True
    row = session.exec(
        select(ConceptTopic.concept_id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(
            ConceptTopic.concept_id == lemma.concept_id,
            Topic.word_type == TopicWordType.WORDS,
        )
        .limit(1)
    ).first()
    return row is not None
