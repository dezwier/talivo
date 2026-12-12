"""Admin concept list (filters, sort, pagination)."""
from __future__ import annotations

from datetime import datetime, timezone
from typing import Dict, List, Optional, Sequence, Tuple

from sqlalchemy import asc, desc, exists, func, select
from sqlmodel import Session

from app.models.concept_topic import ConceptTopic
from app.models.language import Language
from app.models.models import Concept, Lemma, LemmaVersion, Topic
from app.schemas.concept import GenerateImageRequest
from app.services.ai_model_service import current_model, model_order
from app.services.concept_service.acl import user_can_edit_concept
from app.services.concept_service.cefr_topics import align_concept_cefr_and_topics
from app.services.image_service.service import (
    concept_has_on_disk_image,
    generate_concept_image_logic,
    get_concept_ids_with_images,
    get_concept_image_url,
)
from app.services.image_service.versions import concept_ids_with_version
from app.services.lemma_service.generation import run_batch_lemma_generation_sync
from app.services.lemma_service.script import build_default_script_text_subquery
from app.utils.date_range import parse_range
from app.utils.text_utils import ensure_description_capitalized

ALLOWED_ENTRY_KINDS = frozenset({"word", "phrase", "sentence"})
ALLOWED_TOPIC_VISIBILITIES = frozenset({"public", "private"})
ALLOWED_HAS_IMAGE_FLAGS = frozenset({0, 1})
ALLOWED_SORT_COLUMNS = frozenset(
    {
        "id",
        "user_id",
        "updated_by_user_id",
        "term",
        "description",
        "cefr",
        "example_sentence",
        "word_type",
        "attribution",
        "photo_created_at",
        "created_at",
        "updated_at",
        "lemma_count",
    }
)


def validate_concept_list_filters(
    *,
    entry_kinds: Optional[Sequence[str]],
    sort_by: str,
    sort_dir: str,
) -> None:
    if entry_kinds:
        for kind in entry_kinds:
            if kind not in ALLOWED_ENTRY_KINDS:
                raise ValueError(
                    f"invalid entry_kind: {kind}; allowed: {sorted(ALLOWED_ENTRY_KINDS)}"
                )
    if sort_by not in ALLOWED_SORT_COLUMNS:
        raise ValueError(
            f"invalid sort_by: {sort_by}; allowed: {sorted(ALLOWED_SORT_COLUMNS)}"
        )
    if sort_dir not in ("asc", "desc"):
        raise ValueError("sort_dir must be asc or desc")


def get_concept_filter_dimensions(session: Session) -> Tuple[List[str], List[str]]:
    """Distinct cefr and word_type values on concepts (for admin filter UI)."""
    cefr_levels = sorted(
        {
            str(v)
            for v in session.scalars(
                select(Concept.cefr)
                .where(Concept.cefr.isnot(None), Concept.cefr != "")
                .distinct()
                .order_by(Concept.cefr)
            ).all()
            if v is not None
        }
    )
    word_types = sorted(
        {
            str(v)
            for v in session.scalars(
                select(Concept.word_type)
                .where(Concept.word_type.isnot(None), Concept.word_type != "")
                .distinct()
                .order_by(Concept.word_type)
            ).all()
            if v is not None
        }
    )
    return cefr_levels, word_types


def _normalize_has_image_flags(values: Optional[Sequence[int]]) -> Optional[List[int]]:
    if not values:
        return None
    flags = sorted({int(v) for v in values if int(v) in ALLOWED_HAS_IMAGE_FLAGS})
    if not flags or flags == [0, 1]:
        return None
    return flags


def _normalize_topic_visibilities(values: Optional[Sequence[str]]) -> Optional[List[str]]:
    if not values:
        return None
    vis = sorted({str(v).strip().lower() for v in values if str(v).strip().lower() in ALLOWED_TOPIC_VISIBILITIES})
    if not vis or vis == ["private", "public"]:
        return None
    return vis


def filter_concept_ids_by_has_image_disk(
    concept_ids: set[int],
    has_image: Optional[List[int]],
) -> set[int]:
    """Apply has_image filter using per-concept disk checks (not only glob snapshot)."""
    flags = _normalize_has_image_flags(has_image)
    if flags is None:
        return concept_ids
    filtered: set[int] = set()
    for concept_id in concept_ids:
        on_disk = concept_has_on_disk_image(concept_id)
        if flags == [1] and on_disk:
            filtered.add(concept_id)
        elif flags == [0] and not on_disk:
            filtered.add(concept_id)
    return filtered


def filter_concept_ids_for_image_prefill(concept_ids: set[int]) -> set[int]:
    """Drop concepts that already have the current image model's version (prefill never
    overwrites; other models' versions do not count)."""
    return set(concept_ids) - concept_ids_with_version(concept_ids, current_model("image"))


def count_concepts_needing_image_prefill(session: Session, concept_ids: set[int]) -> int:
    """Concepts in the set that still lack the current image model's version."""
    return len(filter_concept_ids_for_image_prefill(concept_ids))


def _build_concept_admin_filters(
    *,
    from_s: Optional[str],
    to_s: Optional[str],
    entry_kinds: Optional[List[str]],
    cefr_levels: Optional[List[str]],
    word_types: Optional[List[str]],
    language_codes: Optional[List[str]],
    user_id: Optional[int],
    term_contains: Optional[str],
    description_contains: Optional[str],
    topic_ids: Optional[List[int]],
    has_image: Optional[List[int]],
    topic_visibility: Optional[List[str]],
    lemma_models: Optional[List[str]] = None,
) -> tuple:
    """Shared WHERE clauses for admin concept list and cron concept-id resolution."""
    start, end = parse_range(from_s, to_s)
    w: list = [Concept.created_at >= start, Concept.created_at < end]

    kinds = [str(k).strip().lower() for k in (entry_kinds or []) if str(k).strip()]
    if kinds:
        w.append(
            exists(
                select(1).where(
                    Lemma.concept_id == Concept.id,
                    Lemma.entry_kind.in_(kinds),
                )
            )
        )

    if cefr_levels:
        w.append(Concept.cefr.in_(list(cefr_levels)))

    if word_types:
        w.append(Concept.word_type.in_(list(word_types)))

    if language_codes:
        langs = [str(c).strip().lower() for c in language_codes if str(c).strip()]
        if langs:
            w.append(
                exists(
                    select(1).where(
                        Lemma.concept_id == Concept.id,
                        Lemma.language_code.in_(langs),
                    )
                )
            )

    if user_id is not None:
        w.append(Concept.user_id == user_id)

    term_q = (term_contains or "").strip()
    if term_q:
        w.append(Concept.term.ilike(f"%{term_q}%"))

    desc_q = (description_contains or "").strip()
    if desc_q:
        w.append(Concept.description.ilike(f"%{desc_q}%"))

    if topic_ids:
        ids = sorted({int(tid) for tid in topic_ids})
        w.append(
            exists(
                select(1).where(
                    ConceptTopic.concept_id == Concept.id,
                    ConceptTopic.topic_id.in_(ids),
                )
            )
        )

    has_image_flags = _normalize_has_image_flags(has_image)
    if has_image_flags == [1]:
        ids_with_images = get_concept_ids_with_images()
        w.append(Concept.id.in_(ids_with_images))
    elif has_image_flags == [0]:
        ids_with_images = get_concept_ids_with_images()
        w.append(~Concept.id.in_(ids_with_images))

    topic_visibilities = _normalize_topic_visibilities(topic_visibility)
    if topic_visibilities:
        w.append(
            exists(
                select(1)
                .select_from(ConceptTopic)
                .join(Topic, Topic.id == ConceptTopic.topic_id)
                .where(
                    ConceptTopic.concept_id == Concept.id,
                    Topic.visibility.in_(topic_visibilities),
                )
            )
        )

    model_clause = _lemma_model_clause(lemma_models, language_codes)
    if model_clause is not None:
        w.append(model_clause)

    return tuple(w)


def _lemma_model_clause(values: Optional[List[str]], language_codes: Optional[List[str]]):
    """``has:<model>`` / ``lacks:<model>`` values, all on one lemma of the concept (in the
    language filter's languages, when set): e.g. has:a + has:b = both, has:a + lacks:b = only a."""
    has, lacks = [], []
    for raw in values or []:
        kind, _, model = str(raw).partition(":")
        model = model.strip()
        if model and kind == "has":
            has.append(model)
        elif model and kind == "lacks":
            lacks.append(model)
    if not has and not lacks:
        return None
    conds = [Lemma.concept_id == Concept.id]
    langs = [str(c).strip().lower() for c in language_codes or [] if str(c).strip()]
    if langs:
        conds.append(Lemma.language_code.in_(langs))
    for model in has:
        conds.append(exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == model))
    for model in lacks:
        conds.append(~exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == model))
    return exists(select(1).where(*conds))


def resolve_concept_ids_for_admin_filters(
    session: Session,
    *,
    from_s: Optional[str],
    to_s: Optional[str],
    entry_kinds: Optional[List[str]],
    cefr_levels: Optional[List[str]],
    word_types: Optional[List[str]],
    language_codes: Optional[List[str]],
    user_id: Optional[int],
    term_contains: Optional[str],
    description_contains: Optional[str],
    topic_ids: Optional[List[int]],
    has_image: Optional[List[int]],
    topic_visibility: Optional[List[str]],
) -> set[int]:
    """Concept IDs matching admin table filters (no pagination/sort)."""
    w = _build_concept_admin_filters(
        from_s=from_s,
        to_s=to_s,
        entry_kinds=entry_kinds,
        cefr_levels=cefr_levels,
        word_types=word_types,
        language_codes=language_codes,
        user_id=user_id,
        term_contains=term_contains,
        description_contains=description_contains,
        topic_ids=topic_ids,
        has_image=has_image,
        topic_visibility=topic_visibility,
    )
    rows = session.scalars(select(Concept.id).where(*w).order_by(Concept.id)).all()
    ids = {int(row) for row in rows if row is not None}
    return filter_concept_ids_by_has_image_disk(ids, has_image)


def list_concepts_admin(
    session: Session,
    *,
    from_s: Optional[str],
    to_s: Optional[str],
    entry_kinds: Optional[List[str]],
    cefr_levels: Optional[List[str]],
    word_types: Optional[List[str]],
    language_codes: Optional[List[str]],
    user_id: Optional[int],
    term_contains: Optional[str],
    description_contains: Optional[str],
    topic_ids: Optional[List[int]],
    has_image: Optional[List[int]],
    topic_visibility: Optional[List[str]],
    sort_by: str,
    sort_dir: str,
    skip: int,
    limit: int,
    lemma_models: Optional[List[str]] = None,
) -> Tuple[List[Tuple[Concept, int]], int]:
    """Paginated concept rows with lemma_count; filters on created_at and optional facets."""
    w = _build_concept_admin_filters(
        from_s=from_s,
        to_s=to_s,
        entry_kinds=entry_kinds,
        cefr_levels=cefr_levels,
        word_types=word_types,
        language_codes=language_codes,
        user_id=user_id,
        term_contains=term_contains,
        description_contains=description_contains,
        topic_ids=topic_ids,
        has_image=has_image,
        topic_visibility=topic_visibility,
        lemma_models=lemma_models,
    )

    count_stmt = select(func.count(Concept.id)).where(*w)
    raw_total = session.scalar(count_stmt)
    total = int(raw_total) if raw_total is not None else 0

    lemma_count_expr = (
        select(func.count(Lemma.id))
        .where(Lemma.concept_id == Concept.id)
        .correlate(Concept)
        .scalar_subquery()
        .label("lemma_count")
    )

    stmt = select(Concept, lemma_count_expr).where(*w)

    order_exprs = {
        "id": Concept.id,
        "user_id": Concept.user_id,
        "updated_by_user_id": Concept.updated_by_user_id,
        "term": Concept.term,
        "description": Concept.description,
        "cefr": Concept.cefr,
        "example_sentence": Concept.example_sentence,
        "word_type": Concept.word_type,
        "attribution": Concept.attribution,
        "photo_created_at": Concept.photo_created_at,
        "created_at": Concept.created_at,
        "updated_at": Concept.updated_at,
        "lemma_count": lemma_count_expr,
    }
    col = order_exprs[sort_by]
    order_fn = asc if sort_dir == "asc" else desc
    stmt = stmt.order_by(order_fn(col), order_fn(Concept.id))

    rows = session.exec(stmt.offset(skip).limit(limit)).all()
    out: List[Tuple[Concept, int]] = []
    for concept, lemma_count in rows:
        out.append((concept, int(lemma_count or 0)))
    return out, total


def fetch_concept_lemma_summaries(
    session: Session,
    concept_ids: List[int],
) -> Dict[int, List[dict]]:
    """Default-script lemma text per concept and language (for admin table tooltips)."""
    if not concept_ids:
        return {}

    default_text = build_default_script_text_subquery()
    stmt = (
        select(
            Lemma.concept_id,
            Lemma.language_code,
            Language.name,
            Lemma.entry_kind,
            default_text.c.default_text,
        )
        .select_from(Lemma)
        .join(Language, Language.code == Lemma.language_code)
        .outerjoin(default_text, default_text.c.lemma_id == Lemma.id)
        .where(Lemma.concept_id.in_(concept_ids))
        .order_by(Lemma.concept_id, Language.name, Lemma.language_code)
    )
    by_concept: Dict[int, List[dict]] = {cid: [] for cid in concept_ids}
    for concept_id, lang_code, lang_name, entry_kind, text in session.exec(stmt).all():
        cid = int(concept_id)
        by_concept.setdefault(cid, []).append(
            {
                "language_code": str(lang_code),
                "language_name": str(lang_name),
                "text": str(text).strip() if text else None,
                "entry_kind": str(entry_kind) if entry_kind is not None else None,
            }
        )
    return by_concept


def fetch_concept_topics_batch(
    session: Session,
    concept_ids: List[int],
) -> Dict[int, List[dict]]:
    """Topic id/name/icon per concept (for admin table + edit modal)."""
    if not concept_ids:
        return {}
    stmt = (
        select(ConceptTopic.concept_id, Topic.id, Topic.name, Topic.icon)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(ConceptTopic.concept_id.in_(concept_ids))
        .order_by(ConceptTopic.concept_id, Topic.name, Topic.id)
    )
    by_concept: Dict[int, List[dict]] = {cid: [] for cid in concept_ids}
    for concept_id, topic_id, name, icon in session.exec(stmt).all():
        cid = int(concept_id)
        by_concept.setdefault(cid, []).append(
            {"id": int(topic_id), "name": str(name), "icon": icon}
        )
    return by_concept


def list_topics_admin(session: Session) -> List[dict]:
    """All topics for admin concept edit picker."""
    rows = session.exec(
        select(Topic).order_by(Topic.name, Topic.id)
    ).scalars().all()
    return [{"id": t.id, "name": t.name, "icon": t.icon} for t in rows if t.id is not None]


def _apply_concept_topic_ids_admin(
    session: Session,
    concept_id: int,
    topic_ids: List[int],
) -> None:
    """Replace concept topic links (admin override — no ownership checks)."""
    unique_ids = sorted({int(tid) for tid in topic_ids})
    for tid in unique_ids:
        if session.get(Topic, tid) is None:
            raise ValueError(f"Topic with ID {tid} not found")

    for concept_topic in session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
    ).scalars().all():
        session.delete(concept_topic)

    for tid in unique_ids:
        session.add(ConceptTopic(concept_id=concept_id, topic_id=tid))


def _optional_stripped(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    stripped = value.strip()
    return stripped if stripped else None


def _stored_description(value: Optional[str]) -> Optional[str]:
    """Description as persisted (capitalized when non-empty)."""
    stripped = _optional_stripped(value)
    if not stripped:
        return None
    return ensure_description_capitalized(stripped)


def _description_compare_key(value: Optional[str]) -> str:
    return _stored_description(value) or ""


def update_concept_admin(
    session: Session,
    *,
    concept_id: int,
    admin_user_id: int,
    term: str,
    description: Optional[str],
    example_sentence: Optional[str],
    cefr: Optional[str],
    word_type: Optional[str],
    attribution: Optional[str],
    topic_ids: Optional[List[int]],
) -> Tuple[Concept, bool]:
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
    concept.updated_at = datetime.now(timezone.utc).replace(tzinfo=None)
    concept.updated_by_user_id = admin_user_id

    if topic_ids is not None:
        _apply_concept_topic_ids_admin(session, concept_id, topic_ids)

    align_concept_cefr_and_topics(session, concept, cefr_is_authoritative=True)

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


def regenerate_concept_image_admin(concept_id: int) -> Optional[str]:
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
