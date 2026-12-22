"""The Cards tab's tables: one page of concepts, lemmas or cards under the filters."""

from __future__ import annotations

from collections import defaultdict
from typing import Any

from sqlalchemy import asc, desc, exists, func, literal, select
from sqlmodel import Session

from app.models.models import (
    Concept,
    ConceptImage,
    GrammarBreakdown,
    Language,
    Lemma,
    LemmaVersion,
)
from app.services.admin_cards.filters import (
    MISSING,
    CardsFilter,
    concept_clauses,
    image_clauses,
    lemma_clauses,
    lemma_languages,
    made_by,
    native_languages,
    text_model,
)
from app.services.admin_cards.prompt_filters import breakdown_prompt, lemma_prompt
from app.services.admin_concept_service import fetch_concept_topics_batch
from app.services.ai_model_service import current_model
from app.services.breakdown_visibility import both_lemmas_clause, visible_breakdown_clause
from app.services.concept_service.pack_order import (
    pack_positions,
    pack_sort_key_subquery,
)
from app.services.image_service.versions import concept_image_urls
from app.services.lemma_service.script import build_default_script_text_subquery

LEMMA_COUNT = select(func.count(Lemma.id)).where(Lemma.concept_id == Concept.id).correlate(Concept).scalar_subquery()
CONCEPT_SORTS = {
    "id": Concept.id, "term": Concept.term, "cefr": Concept.cefr, "word_type": Concept.word_type,
    "created_at": Concept.created_at, "lemma_count": LEMMA_COUNT,
}
PACK_SORT = "pack"  # level, pack number, then the concept's number in its pack
LEMMA_SORTS = {"id": Lemma.id, "language": Lemma.language_code, "updated_at": Lemma.updated_at, "term": Concept.term}


def _page(stmt, sort_col, sort_dir: str, tie, skip: int, limit: int):
    order = asc if sort_dir == "asc" else desc
    return stmt.order_by(order(sort_col), order(tie)).offset(skip).limit(limit)


def _sort(sorts: dict, sort_by: str):
    if sort_by not in sorts:
        raise ValueError(f"invalid sort_by: {sort_by}; allowed: {sorted(sorts)}")
    return sorts[sort_by]


def _models_by(session: Session, column, key, ids: list[int]) -> dict[int, list[str]]:
    out: dict[int, list[str]] = defaultdict(list)
    if ids:
        for owner, model in session.exec(select(key, column).where(key.in_(ids))).all():
            out[int(owner)].append(str(model))
    return out


def concept_rows(
    session: Session, f: CardsFilter, *, sort_by: str, sort_dir: str, skip: int, limit: int,
) -> tuple[list[dict[str, Any]], int]:
    where = [*concept_clauses(f), *image_clauses(f)]
    total = int(session.exec(select(func.count(Concept.id)).where(*where)).one()[0] or 0)
    stmt = select(Concept, LEMMA_COUNT).where(*where)
    packs = pack_sort_key_subquery(session) if sort_by == PACK_SORT else None
    if packs is not None:
        # Pack by pack, each in its own order; concepts in no pack come last either way.
        stmt = stmt.outerjoin(packs, packs.c.concept_id == Concept.id)
        sort_col = (asc if sort_dir == "asc" else desc)(packs.c.pack_key).nulls_last()
        stmt = stmt.order_by(sort_col, Concept.id).offset(skip).limit(limit)
    else:
        stmt = _page(stmt, Concept.id if sort_by == PACK_SORT else _sort(CONCEPT_SORTS, sort_by), sort_dir, Concept.id, skip, limit)
    rows = session.exec(stmt).all()
    ids = [int(c.id) for c, _ in rows]
    positions = pack_positions(session, ids)
    topics = fetch_concept_topics_batch(session, ids)
    images = concept_image_urls(session, ids)
    image_models = _models_by(session, ConceptImage.model, ConceptImage.concept_id, ids)
    lemma_rows = session.exec(
        select(Lemma.concept_id, func.lower(Lemma.language_code)).where(Lemma.concept_id.in_(ids))
    ).all() if ids else []
    langs: dict[int, list[str]] = defaultdict(list)
    for cid, lang in lemma_rows:
        langs[int(cid)].append(str(lang))
    image_model = current_model("image")
    items = []
    for concept, n_lemmas in rows:
        made = sorted(image_models.get(concept.id, []))
        items.append({
            "id": concept.id,
            "term": concept.term,
            "description": concept.description,
            "example_sentence": concept.example_sentence,
            "cefr": concept.cefr,
            "word_type": concept.word_type,
            "attribution": concept.attribution,
            "user_id": concept.user_id,
            "created_at": concept.created_at,
            "topics": topics.get(concept.id, []),
            "pack_position": positions.get(concept.id),
            "image_url": images.get(concept.id),
            "image_models": made,
            "image_state": "current" if image_model in made else "older" if made else "none",
            "lemma_count": int(n_lemmas or 0),
            "lemma_languages": sorted(langs.get(concept.id, [])),
        })
    return items, total


def lemma_rows(
    session: Session, f: CardsFilter, *, sort_by: str, sort_dir: str, skip: int, limit: int,
) -> tuple[list[dict[str, Any]], int]:
    where = [*lemma_clauses(f), *lemma_prompt(session, f), func.lower(Lemma.language_code).in_(lemma_languages(session, f))]
    sel = made_by(f)
    if sel == MISSING:
        where.append(literal(False))  # a missing lemma has no row
    elif sel:
        where.append(exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == sel))
    total = int(session.exec(select(func.count(Lemma.id)).where(*where)).one()[0] or 0)
    text = build_default_script_text_subquery()
    rows = session.exec(
        _page(
            select(Lemma, Concept.term, text.c.default_text)
            .join(Concept, Concept.id == Lemma.concept_id)
            .outerjoin(text, text.c.lemma_id == Lemma.id)
            .where(*where),
            _sort(LEMMA_SORTS, sort_by), sort_dir, Lemma.id, skip, limit,
        )
    ).all()
    ids = [int(lemma.id) for lemma, _, _ in rows]
    versions = _models_by(session, LemmaVersion.model, LemmaVersion.lemma_id, ids)
    breakdowns = _models_by(session, GrammarBreakdown.explanation_language_code, GrammarBreakdown.lemma_id, ids)
    model = text_model(f)
    items = []
    for lemma, concept_term, default_text in rows:
        made = sorted(versions.get(lemma.id, []))
        items.append({
            "id": lemma.id,
            "concept_id": lemma.concept_id,
            "concept_term": concept_term,
            "language": lemma.language_code.lower(),
            "text": default_text,
            "ipa": lemma.ipa,
            "description": lemma.description,
            "entry_kind": str(getattr(lemma.entry_kind, "value", lemma.entry_kind)),
            "models": made,
            "state": "current" if model in made else "older" if made else "human",
            "has_audio": lemma.audio_mtime is not None,
            "breakdown_count": len(breakdowns.get(lemma.id, [])),
            "updated_at": lemma.updated_at or lemma.created_at,
        })
    return items, total


def card_rows(
    session: Session, f: CardsFilter, *, state: str | None, sort_dir: str, skip: int, limit: int,
) -> tuple[list[dict[str, Any]], int]:
    """(lemma, explanation language) pairs of concepts with a lemma in both; ``state`` keeps current / older / missing ones."""
    natives = native_languages(session, f)
    model = text_model(f)
    lang_col = func.lower(Lemma.language_code)
    native = func.lower(Language.code)
    pairs = (
        select(Lemma.id.label("lemma_id"), native.label("native"))
        .join(Language, native.in_(natives) & (native != lang_col))
        .where(*lemma_clauses(f), lang_col.in_(lemma_languages(session, f)), both_lemmas_clause(native))
    )
    gb = GrammarBreakdown
    # Only the notes a card shows count (the model of the lemma version shown).
    has_row = select(gb.id).where(
        gb.lemma_id == Lemma.id, func.lower(gb.explanation_language_code) == native, visible_breakdown_clause(gb),
    )
    if f.prompt_status:
        pairs = pairs.where(has_row.where(*breakdown_prompt(session, f)).exists())
    sel = made_by(f)
    if sel == MISSING:
        pairs = pairs.where(~has_row.exists())
    elif sel:
        pairs = pairs.where(has_row.where(gb.model == sel).exists())
    if state in ("current", "older", "missing"):
        has_current = has_row.where(gb.model == model)
        if state == "current":
            pairs = pairs.where(has_current.exists())
        elif state == "older":
            pairs = pairs.where(has_row.exists(), ~has_current.exists())
        else:
            pairs = pairs.where(~has_row.exists())
    sub = pairs.subquery()
    total = int(session.exec(select(func.count()).select_from(sub)).one()[0] or 0)
    order = asc if sort_dir == "asc" else desc
    page = session.exec(
        select(sub.c.lemma_id, sub.c.native).order_by(order(sub.c.lemma_id), sub.c.native).offset(skip).limit(limit)
    ).all()
    ids = sorted({int(lid) for lid, _ in page})
    text = build_default_script_text_subquery()
    lemmas = {
        int(lemma.id): (lemma, term, default_text)
        for lemma, term, default_text in session.exec(
            select(Lemma, Concept.term, text.c.default_text)
            .join(Concept, Concept.id == Lemma.concept_id)
            .outerjoin(text, text.c.lemma_id == Lemma.id)
            .where(Lemma.id.in_(ids or [literal(-1)]))
        ).all()
    }
    stored: dict[tuple[int, str], list[tuple[str, str, Any]]] = defaultdict(list)
    if ids:
        for lid, lang, by_model, writer, created in session.exec(
            select(GrammarBreakdown.lemma_id, func.lower(GrammarBreakdown.explanation_language_code),
                   GrammarBreakdown.model, GrammarBreakdown.generated_by, GrammarBreakdown.created_at)
            .join(Lemma, Lemma.id == GrammarBreakdown.lemma_id)
            .where(GrammarBreakdown.lemma_id.in_(ids), visible_breakdown_clause(), *breakdown_prompt(session, f))
        ).all():
            stored[(int(lid), str(lang))].append((str(by_model), str(writer or by_model), created))
    items = []
    for lemma_id, native_code in page:
        lemma, concept_term, default_text = lemmas[int(lemma_id)]
        made = stored.get((int(lemma_id), str(native_code)), [])
        models = sorted(m for m, _, _ in made)
        items.append({
            "lemma_id": lemma.id,
            "concept_id": lemma.concept_id,
            "concept_term": concept_term,
            "language": lemma.language_code.lower(),
            "native": native_code,
            "text": default_text,
            "entry_kind": str(getattr(lemma.entry_kind, "value", lemma.entry_kind)),
            "models": models,
            "state": "current" if model in models else "older" if models else "missing",
            "writers": sorted({w for _, w, _ in made}),
            "created_at": max((c for _, _, c in made), default=None),
        })
    return items, total
