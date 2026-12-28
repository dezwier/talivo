"""Shared context for lemma-generation prompts and validation."""
from __future__ import annotations

from dataclasses import dataclass
from typing import Optional

from sqlmodel import Session, select

from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import LemmaEntryKind
from app.models.topic import Topic


@dataclass(frozen=True)
class LemmaGenerationContext:
    term: str
    description: Optional[str] = None
    attribution: Optional[str] = None
    topic_description: Optional[str] = None
    word_type: Optional[str] = None
    cefr: Optional[str] = None
    example_sentence: Optional[str] = None

    @property
    def entry_kind(self) -> str:
        if self.word_type and self.word_type.strip():
            return LemmaEntryKind.WORD.value
        return LemmaEntryKind.SENTENCE.value

    @property
    def is_word(self) -> bool:
        return self.entry_kind == LemmaEntryKind.WORD.value


def load_lemma_generation_context(
    session: Session,
    *,
    concept_id: Optional[int],
    term: str,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
) -> LemmaGenerationContext:
    """Merge request fields with concept metadata when concept_id is set.

    A card made in the app is classified first (word or sentence, one model call for all its
    languages), which commits ``session``.
    """
    if concept_id is not None:
        # Imported late: classification needs the lemma service, which needs the prompts, which need this.
        from app.services.lemma_service.classification import ensure_card_classified

        ensure_card_classified(session, concept_id)

    resolved_term = (term or "").strip()
    resolved_description = (description or "").strip() or None
    resolved_attribution = (attribution or "").strip() or None
    topic_description: Optional[str] = None
    word_type: Optional[str] = None
    cefr: Optional[str] = None
    example_sentence: Optional[str] = None

    if concept_id is not None:
        concept = session.get(Concept, concept_id)
        if concept is not None:
            if concept.term and concept.term.strip():
                resolved_term = concept.term.strip()
            if concept.description and concept.description.strip():
                resolved_description = concept.description.strip()
            if concept.attribution and concept.attribution.strip():
                resolved_attribution = concept.attribution.strip()
            word_type = (concept.word_type or "").strip() or None
            cefr = (concept.cefr or "").strip() or None
            example_sentence = (concept.example_sentence or "").strip() or None

        concept_topic = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id).limit(1)
        ).first()
        if concept_topic is not None:
            topic = session.get(Topic, concept_topic.topic_id)
            if topic and topic.description and topic.description.strip():
                topic_description = topic.description.strip()

    if not resolved_term:
        raise ValueError("term cannot be empty")

    return LemmaGenerationContext(
        term=resolved_term,
        description=resolved_description,
        attribution=resolved_attribution,
        topic_description=topic_description,
        word_type=word_type,
        cefr=cefr,
        example_sentence=example_sentence,
    )
