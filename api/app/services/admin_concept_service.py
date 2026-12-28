"""Admin concept edits: fields, topics, regenerated lemmas and image (the Cards tab)."""
from __future__ import annotations

from datetime import UTC, datetime

from sqlalchemy import select
from sqlmodel import Session

from app.models.concept_topic import ConceptTopic
from app.models.enums import CardKind
from app.models.models import Concept, Lemma, Topic
from app.schemas.concept import GenerateImageRequest
from app.services.ai_model_service import current_model, model_order
from app.services.concept_service.acl import user_can_edit_concept
from app.services.concept_service.cefr_topics import align_concept_cefr_and_topics, level_deck_ids
from app.services.concept_service.pack_twins import PackTwinError, check_pack_twin, pack_state
from app.services.concept_service.topic_links import (
    check_decks_match_kind,
    check_words_pack_holds_words,
    set_concept_topic_links,
)
from app.services.image_service.service import (
    generate_concept_image_logic,
    get_concept_image_url,
)
from app.services.lemma_service.generation import run_batch_lemma_generation_sync
from app.utils.text_utils import ensure_description_capitalized


def fetch_concept_topics_batch(
    session: Session,
    concept_ids: list[int],
) -> dict[int, list[dict]]:
    """Topic id/name/icon per concept (for admin table + edit modal)."""
    if not concept_ids:
        return {}
    stmt = (
        select(ConceptTopic.concept_id, Topic.id, Topic.name, Topic.icon)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(ConceptTopic.concept_id.in_(concept_ids))
        .order_by(ConceptTopic.concept_id, Topic.name, Topic.id)
    )
    by_concept: dict[int, list[dict]] = {cid: [] for cid in concept_ids}
    for concept_id, topic_id, name, icon in session.exec(stmt).all():
        cid = int(concept_id)
        by_concept.setdefault(cid, []).append(
            {"id": int(topic_id), "name": str(name), "icon": icon}
        )
    return by_concept


def list_topics_admin(session: Session) -> list[dict]:
    """All topics for admin concept edit picker."""
    rows = session.exec(
        select(Topic).order_by(Topic.name, Topic.id)
    ).scalars().all()
    return [{"id": t.id, "name": t.name, "icon": t.icon} for t in rows if t.id is not None]

def _apply_concept_topic_ids_admin(
    session: Session,
    concept_id: int,
    topic_ids: list[int],
) -> None:
    """Replace concept topic links (admin override — no ownership checks)."""
    unique_ids = sorted({int(tid) for tid in topic_ids})
    for tid in unique_ids:
        if session.get(Topic, tid) is None:
            raise ValueError(f"Topic with ID {tid} not found")

    set_concept_topic_links(session, concept_id, unique_ids)


def _align_kind_with_decks(session: Session, concept: Concept) -> None:
    """A card in a level deck is a words card, and all its decks are of its kind. Raises ValueError."""
    session.flush()
    topic_ids = session.scalars(
        select(ConceptTopic.topic_id).where(ConceptTopic.concept_id == concept.id)
    ).all()
    if level_deck_ids(session, topic_ids):
        concept.kind = CardKind.WORDS
    check_decks_match_kind(session, concept.kind, sorted(topic_ids))


def _optional_stripped(value: str | None) -> str | None:
    if value is None:
        return None
    stripped = value.strip()
    return stripped if stripped else None


def _stored_description(value: str | None) -> str | None:
    """Description as persisted (capitalized when non-empty)."""
    stripped = _optional_stripped(value)
    if not stripped:
        return None
    return ensure_description_capitalized(stripped)


def _description_compare_key(value: str | None) -> str:
    return _stored_description(value) or ""


def update_concept_admin(
    session: Session,
    *,
    concept_id: int,
    admin_user_id: int,
    term: str,
    description: str | None,
    example_sentence: str | None,
    cefr: str | None,
    word_type: str | None,
    attribution: str | None,
    topic_ids: list[int] | None,
) -> tuple[Concept, bool]:
    """Update concept lexicon fields.

    Returns whether lemmas should be regenerated. Only term, description, and
    example_sentence changes trigger regeneration; topics, CEFR, word type,
    attribution, and photo metadata do not.
    """
    concept = session.get(Concept, concept_id)
    if not concept:
        raise ValueError(f"Concept with id {concept_id} not found")
    if not user_can_edit_concept(session, concept_id, admin_user_id):
        raise ValueError("Cannot update this concept")

    term_stripped = term.strip()
    if not term_stripped:
        raise ValueError("Term cannot be empty")

    before = pack_state(session, concept)
    old_term = (concept.term or "").strip()
    old_description = _description_compare_key(concept.description)
    old_example = (concept.example_sentence or "").strip()

    new_description = _stored_description(description)
    new_example = _optional_stripped(example_sentence)
    new_cefr = _optional_stripped(cefr)
    new_word_type = _optional_stripped(word_type)
    new_attribution = _optional_stripped(attribution)

    should_regenerate = (
        term_stripped != old_term
        or _description_compare_key(new_description) != old_description
        or (new_example or "") != old_example
    )

    concept.term = term_stripped
    concept.description = new_description
    concept.example_sentence = new_example
    concept.cefr = new_cefr
    concept.word_type = new_word_type
    concept.attribution = new_attribution
    concept.updated_at = datetime.now(UTC).replace(tzinfo=None)
    concept.updated_by_user_id = admin_user_id

    if topic_ids is not None:
        _apply_concept_topic_ids_admin(session, concept_id, topic_ids)

    align_concept_cefr_and_topics(session, concept, cefr_is_authoritative=True)
    try:
        check_words_pack_holds_words(session, concept)
        _align_kind_with_decks(session, concept)
    except ValueError:
        session.rollback()
        raise
    try:
        check_pack_twin(session, concept, before)
    except PackTwinError:
        session.rollback()
        raise

    session.add(concept)
    session.commit()
    session.refresh(concept)

    return concept, should_regenerate


def count_concept_lemma_languages(session: Session, concept_id: int) -> int:
    """Distinct lemma language codes on a concept (for admin regen scheduling)."""
    return len(
        session.scalars(
            select(Lemma.language_code)
            .where(Lemma.concept_id == concept_id)
            .distinct()
            .order_by(Lemma.language_code)
        ).all()
    )


def regenerate_concept_lemmas_for_admin(concept_id: int) -> int:
    """Regenerate lemmas in all languages that already exist for this concept (own DB session)."""
    from app.core.database import engine

    with Session(engine) as session:
        concept = session.get(Concept, concept_id)
        if not concept:
            return 0
        language_codes = list(
            session.scalars(
                select(Lemma.language_code)
                .where(Lemma.concept_id == concept_id)
                .distinct()
                .order_by(Lemma.language_code)
            ).all()
        )
        if not language_codes:
            return 0
        term = concept.term
        description = concept.description
        attribution = concept.attribution

    run_batch_lemma_generation_sync(
        term=term,
        target_language_codes=language_codes,
        description=description,
        attribution=attribution,
        concept_id=concept_id,
        user_id=None,
        notify_card_ready=True,
    )
    return len(language_codes)


def regenerate_concept_image_admin(concept_id: int) -> str | None:
    """Generate the current image model's version of a concept image (other models' versions
    stay); returns its public URL."""
    from app.core.database import engine

    with Session(engine) as session:
        concept = session.get(Concept, concept_id)
        if not concept:
            raise ValueError(f"Concept with id {concept_id} not found")
        generate_concept_image_logic(
            session,
            GenerateImageRequest(concept_id=concept_id),
        )
        session.commit()
    return get_concept_image_url(concept_id, order=model_order("image", current_model("image")))
