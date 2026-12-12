"""What each generate button of the Cards tab would make, given the filters.

Every level has two modes. Without rerun a button fills what the current model has not made yet
(as the nightly prefill does); with rerun it also makes again what the current model already
made, in place of that version. What a person made is never redone: a learner's image (it may
be their photo) and a lemma typed by hand.

- image: concepts with a term, without the current image model's image;
- lemma: (concept, language) pairs without a lemma, or with an AI lemma that has no version of
  the current text model;
- breakdown: (lemma, explanation language) pairs of lemmas the current text model wrote, without
  its breakdown (a card shows only the notes of the model whose text it shows).

Lists come in the order the nightly jobs use: topic level first (A1.1 before A1.2), then id.
"""

from __future__ import annotations

from collections import defaultdict
from typing import Literal

from sqlalchemy import case, exists, func, literal, select
from sqlmodel import Session

from app.crons.topic_filter import topic_level_key
from app.models.models import (
    Concept,
    ConceptImage,
    GrammarBreakdown,
    Lemma,
    LemmaVersion,
)
from app.services.admin_cards.filters import (
    MISSING,
    CardsFilter,
    concept_clauses,
    concept_ids_query,
    image_clauses,
    learner_concept_clause,
    lemma_clauses,
    lemma_languages,
    made_by,
    native_languages,
    text_model,
    topic_level_by_concept,
)
from app.services.ai_model_service import current_model, model_order
from app.services.grammar_breakdown_service.visibility import (
    model_rank,
    newest_text_clause,
    visible_breakdown_clause,
)

LemmaState = Literal["current", "older", "human", "missing"]
JobKind = Literal["image", "lemma", "breakdown"]


def _level_order(session: Session, concept_ids: list[int]):
    levels = topic_level_by_concept(session, sorted(set(concept_ids)))
    return lambda concept_id: topic_level_key(levels.get(concept_id))


# --- Concepts: images ---------------------------------------------------------------------------


def _image_candidates_query(f: CardsFilter):
    return (
        select(Concept.id, Concept.term)
        .where(*concept_clauses(f), *image_clauses(f), func.trim(Concept.term) != "")
        .where(~(exists().where(ConceptImage.concept_id == Concept.id) & learner_concept_clause()))
        .where(~exists().where(ConceptImage.concept_id == Concept.id, ConceptImage.model == current_model("image")))
    )


def count_image_candidates(session: Session, f: CardsFilter) -> int:
    sub = _image_candidates_query(f).subquery()
    return int(session.exec(select(func.count()).select_from(sub)).one()[0] or 0)


def image_candidates(session: Session, f: CardsFilter) -> list[tuple[int, str]]:
    """(concept_id, term)."""
    rows = [(int(cid), str(term).strip()) for cid, term in session.exec(_image_candidates_query(f)).all()]
    level = _level_order(session, [cid for cid, _ in rows])
    rows.sort(key=lambda r: (level(r[0]), r[0]))
    return rows


# --- Lemmas -------------------------------------------------------------------------------------


def lemma_states(session: Session, f: CardsFilter) -> dict[tuple[int, str], LemmaState]:
    """(concept_id, language) -> the state of that lemma against the newest model, for every
    matching concept and language in play, narrowed by the model filter (``made_by``). With an
    entry kind filter only existing lemmas count (a missing one has no kind)."""
    newest, sel = current_model("text"), made_by(f)
    langs = lemma_languages(session, f)
    has_any = exists().where(LemmaVersion.lemma_id == Lemma.id)
    has_newest = exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == newest)
    stmt = select(
        Lemma.concept_id,
        func.lower(Lemma.language_code),
        case((has_newest, 2), (has_any, 1), else_=0),
    ).where(*lemma_clauses(f), func.lower(Lemma.language_code).in_(langs))
    if sel and sel != MISSING:
        stmt = stmt.where(exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == sel))
    rank = {2: "current", 1: "older", 0: "human"}
    order = ("current", "older", "human")
    states: dict[tuple[int, str], LemmaState] = {}
    for concept_id, lang, score in session.exec(stmt).all():
        key = (int(concept_id), str(lang))
        state = rank[int(score)]
        # Several lemmas of one pair (cards without a topic): the most made one counts.
        if key not in states or order.index(state) < order.index(states[key]):
            states[key] = state
    if not f.entry_kinds and sel in (None, MISSING):
        for cid in session.exec(concept_ids_query(f)).scalars():
            for lang in langs:
                states.setdefault((int(cid), lang), "missing")
    if sel == MISSING:
        states = {key: state for key, state in states.items() if state == "missing"}
    return states


def to_make(state: str) -> bool:
    """Whether the newest model makes this: what it hasn't made yet. What a person typed stays."""
    return state in ("missing", "older")


def lemma_candidates(session: Session, f: CardsFilter) -> list[tuple[int, str]]:
    """(concept_id, language)."""
    pairs = [key for key, state in lemma_states(session, f).items() if to_make(state)]
    level = _level_order(session, [cid for cid, _ in pairs])
    pairs.sort(key=lambda p: (level(p[0]), p[0], p[1]))
    return pairs


# --- Cards: grammar breakdowns ------------------------------------------------------------------


def _filtered_lemmas(session: Session, f: CardsFilter) -> list[tuple[int, int, str, bool]]:
    """(lemma_id, concept_id, language, the newest model wrote its text) of the lemmas in play."""
    langs = lemma_languages(session, f)
    return [
        (int(lid), int(cid), str(lang), bool(newest))
        for lid, cid, lang, newest in session.exec(
            select(Lemma.id, Lemma.concept_id, func.lower(Lemma.language_code), newest_text_clause())
            .where(*lemma_clauses(f), func.lower(Lemma.language_code).in_(langs))
        ).all()
    ]


def _shown_notes(f: CardsFilter, natives: list[str], langs: list[str]):
    """Per (lemma, native) with notes a card shows: the shown model's rank, and whether the
    newest model wrote the lemma's text."""
    order = model_order("text")
    lang_col = func.lower(Lemma.language_code)
    native_col = func.lower(GrammarBreakdown.explanation_language_code)
    return (
        select(
            lang_col.label("lang"),
            native_col.label("native"),
            GrammarBreakdown.lemma_id.label("lemma_id"),
            func.min(model_rank(GrammarBreakdown.model, order)).label("rank"),
            func.max(case((newest_text_clause(), 1), else_=0)).label("newest"),
        )
        .join(Lemma, Lemma.id == GrammarBreakdown.lemma_id)
        .where(*lemma_clauses(f), lang_col.in_(langs), native_col.in_(natives), native_col != lang_col)
        .where(visible_breakdown_clause())
        .group_by(lang_col, native_col, GrammarBreakdown.lemma_id)
    )


def _ranks(f: CardsFilter) -> tuple[list[str], int | None, int | None]:
    """The model order, the newest model's place in it, and the filtered model's (None: none)."""
    order = model_order("text")
    newest, sel = current_model("text"), made_by(f)
    pos = {m: i for i, m in enumerate(order)}
    return order, pos.get(newest), (pos.get(sel, -1) if sel and sel != MISSING else None)


def _wanted(sel: str | None, sel_rank: int | None, rank: int | None, newest_rank: int | None) -> bool:
    """Whether a pair whose shown notes have ``rank`` (None: none) is in the model filter and the
    newest model makes it."""
    if rank == newest_rank and rank is not None:
        return False
    if sel is None:
        return True
    if sel == MISSING:
        return rank is None
    return rank is not None and rank == sel_rank


def breakdown_candidates(session: Session, f: CardsFilter) -> list[tuple[int, str, str]]:
    """(lemma_id, lemma language, explanation language): only lemmas whose text the newest model
    wrote (else its notes would not be shown: make the lemma first)."""
    sel = made_by(f)
    _order, newest_rank, sel_rank = _ranks(f)
    natives = native_languages(session, f)
    lemmas = [row for row in _filtered_lemmas(session, f) if row[3]]
    shown = {
        (int(lemma_id), str(native)): int(rank)
        for _lang, native, lemma_id, rank, _newest in session.exec(
            _shown_notes(f, natives, lemma_languages(session, f))
        ).all()
    }
    level = _level_order(session, [cid for _, cid, _, _ in lemmas])
    lemmas.sort(key=lambda r: (level(r[1]), r[1], r[2], r[0]))
    out: list[tuple[int, str, str]] = []
    for lemma_id, _cid, lang, _newest in lemmas:
        for native in natives:
            if native != lang and _wanted(sel, sel_rank, shown.get((lemma_id, native)), newest_rank):
                out.append((lemma_id, lang, native))
    return out


def count_breakdown_pairs(session: Session, f: CardsFilter) -> dict[tuple[str, str], dict[str, int]]:
    """(lemma language, native) -> {"total", "current", "older", "to_make"}, counting only the notes
    a card shows, narrowed by the model filter. ``to_make`` leaves out lemmas only an older model
    wrote: notes made now would not be shown."""
    natives = native_languages(session, f)
    langs = lemma_languages(session, f)
    sel = made_by(f)
    _order, newest_rank, sel_rank = _ranks(f)
    lemma_counts: dict[str, dict[bool, int]] = defaultdict(lambda: {True: 0, False: 0})
    for lang, newest, n in session.exec(
        select(func.lower(Lemma.language_code), newest_text_clause(), func.count(Lemma.id))
        .where(*lemma_clauses(f), func.lower(Lemma.language_code).in_(langs))
        .group_by(func.lower(Lemma.language_code), newest_text_clause())
    ).all():
        lemma_counts[str(lang)][bool(newest)] += int(n)
    per_pair = _shown_notes(f, natives, langs).subquery()
    noted: dict[tuple[str, str], list[tuple[bool, int, int]]] = defaultdict(list)
    for lang, native, newest, rank, n in session.exec(
        select(per_pair.c.lang, per_pair.c.native, per_pair.c.newest, per_pair.c.rank, func.count())
        .group_by(per_pair.c.lang, per_pair.c.native, per_pair.c.newest, per_pair.c.rank)
    ).all():
        noted[(str(lang), str(native))].append((bool(newest), int(rank), int(n)))
    out: dict[tuple[str, str], dict[str, int]] = {}
    for lang, counts in lemma_counts.items():
        for native in natives:
            if native == lang:
                continue
            rows = noted.get((lang, native), [])
            makeable = counts[True] - sum(n for newest, _r, n in rows if newest)
            if sel is None:
                total = counts[True] + counts[False]
                current = sum(n for _nw, r, n in rows if r == newest_rank)
                older = sum(n for _nw, r, n in rows if r != newest_rank)
            elif sel == MISSING:
                total, current, older = counts[True] + counts[False] - sum(n for *_x, n in rows), 0, 0
            else:
                total = sum(n for _nw, r, n in rows if r == sel_rank)
                current = total if sel_rank == newest_rank else 0
                older = total - current
            to_make = sum(
                n for newest, r, n in rows if newest and _wanted(sel, sel_rank, r, newest_rank)
            ) + (makeable if sel in (None, MISSING) else 0)
            out[(lang, native)] = {"total": total, "current": current, "older": older, "to_make": to_make}
    return out


def count_breakdown_candidates(cell: dict[str, int]) -> int:
    """How many of a pair's cards the generate button makes."""
    return cell["to_make"]


def candidates_for(session: Session, kind: JobKind, f: CardsFilter) -> list[tuple]:
    if kind == "image":
        return image_candidates(session, f)
    if kind == "lemma":
        return lemma_candidates(session, f)
    return breakdown_candidates(session, f)
