"""What each generate button of the Cards tab would make, given the filters.

Every level has two modes. Without rerun a button fills what the current model has not made yet
(as the nightly prefill does); with rerun it also makes again what the current model already
made, in place of that version. What a person made is never redone: a learner's image (it may
be their photo) and a lemma typed by hand.

- image: concepts with a term, without the current image model's image;
- lemma: (concept, language) pairs without a lemma, or with an AI lemma that has no version of
  the current text model;
- breakdown: (lemma, explanation language) pairs without the current text model's breakdown.

Lists come in the order the nightly jobs use: topic level first (A1.1 before A1.2), then id.
"""

from __future__ import annotations

from collections import defaultdict
from typing import Literal

from sqlalchemy import case, exists, func, select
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
    CardsFilter,
    concept_clauses,
    concept_ids_query,
    learner_concept_clause,
    lemma_clauses,
    lemma_languages,
    native_languages,
    topic_level_by_concept,
)
from app.services.ai_model_service import current_model

LemmaState = Literal["current", "older", "human", "missing"]
JobKind = Literal["image", "lemma", "breakdown"]


def _level_order(session: Session, concept_ids: list[int]):
    levels = topic_level_by_concept(session, sorted(set(concept_ids)))
    return lambda concept_id: topic_level_key(levels.get(concept_id))


# --- Concepts: images ---------------------------------------------------------------------------


def _image_candidates_query(f: CardsFilter, *, rerun: bool):
    stmt = (
        select(Concept.id, Concept.term)
        .where(*concept_clauses(f), func.trim(Concept.term) != "")
        .where(~(exists().where(ConceptImage.concept_id == Concept.id) & learner_concept_clause()))
    )
    if not rerun:
        stmt = stmt.where(~exists().where(
            ConceptImage.concept_id == Concept.id, ConceptImage.model == current_model("image"),
        ))
    return stmt


def count_image_candidates(session: Session, f: CardsFilter, *, rerun: bool) -> int:
    sub = _image_candidates_query(f, rerun=rerun).subquery()
    return int(session.exec(select(func.count()).select_from(sub)).one()[0] or 0)


def image_candidates(session: Session, f: CardsFilter, *, rerun: bool) -> list[tuple[int, str]]:
    """(concept_id, term)."""
    rows = [(int(cid), str(term).strip()) for cid, term in session.exec(_image_candidates_query(f, rerun=rerun)).all()]
    level = _level_order(session, [cid for cid, _ in rows])
    rows.sort(key=lambda r: (level(r[0]), r[0]))
    return rows


# --- Lemmas -------------------------------------------------------------------------------------


def lemma_states(session: Session, f: CardsFilter) -> dict[tuple[int, str], LemmaState]:
    """(concept_id, language) -> the state of that lemma, for every matching concept and language
    in play. With an entry kind filter only existing lemmas count (a missing one has no kind)."""
    model = current_model("text")
    langs = lemma_languages(session, f)
    has_any = exists().where(LemmaVersion.lemma_id == Lemma.id)
    has_current = exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == model)
    rows = session.exec(
        select(
            Lemma.concept_id,
            func.lower(Lemma.language_code),
            case((has_current, 2), (has_any, 1), else_=0),
        ).where(*lemma_clauses(f), func.lower(Lemma.language_code).in_(langs))
    ).all()
    rank = {2: "current", 1: "older", 0: "human"}
    states: dict[tuple[int, str], LemmaState] = {}
    for concept_id, lang, score in rows:
        key = (int(concept_id), str(lang))
        state = rank[int(score)]
        # Several lemmas of one pair (cards without a topic): the most made one counts.
        if key not in states or ("current", "older", "human").index(state) < ("current", "older", "human").index(states[key]):
            states[key] = state
    if not f.entry_kinds:
        for cid in session.exec(concept_ids_query(f)).scalars():
            for lang in langs:
                states.setdefault((int(cid), lang), "missing")
    return states


def _lemma_wanted(state: LemmaState, *, rerun: bool) -> bool:
    return state in ("missing", "older") or (rerun and state == "current")


def count_lemma_candidates(states: dict[tuple[int, str], LemmaState], *, rerun: bool) -> int:
    return sum(1 for state in states.values() if _lemma_wanted(state, rerun=rerun))


def lemma_candidates(session: Session, f: CardsFilter, *, rerun: bool) -> list[tuple[int, str]]:
    """(concept_id, language)."""
    pairs = [key for key, state in lemma_states(session, f).items() if _lemma_wanted(state, rerun=rerun)]
    level = _level_order(session, [cid for cid, _ in pairs])
    pairs.sort(key=lambda p: (level(p[0]), p[0], p[1]))
    return pairs


# --- Cards: grammar breakdowns ------------------------------------------------------------------


def _filtered_lemmas(session: Session, f: CardsFilter) -> list[tuple[int, int, str]]:
    """(lemma_id, concept_id, language) of the lemmas in play."""
    langs = lemma_languages(session, f)
    return [
        (int(lid), int(cid), str(lang))
        for lid, cid, lang in session.exec(
            select(Lemma.id, Lemma.concept_id, func.lower(Lemma.language_code))
            .where(*lemma_clauses(f), func.lower(Lemma.language_code).in_(langs))
        ).all()
    ]


def breakdown_rows_by_pair(
    session: Session, f: CardsFilter, natives: list[str],
) -> dict[tuple[int, str], tuple[bool, list[str]]]:
    """(lemma_id, native) -> (has the current model's, models that have one), for stored rows."""
    model = current_model("text")
    lemma_ids = select(Lemma.id).where(*lemma_clauses(f), func.lower(Lemma.language_code).in_(lemma_languages(session, f)))
    out: dict[tuple[int, str], tuple[bool, list[str]]] = {}
    models: dict[tuple[int, str], list[str]] = defaultdict(list)
    for lemma_id, native, made_by in session.exec(
        select(GrammarBreakdown.lemma_id, func.lower(GrammarBreakdown.explanation_language_code), GrammarBreakdown.model)
        .where(GrammarBreakdown.lemma_id.in_(lemma_ids), func.lower(GrammarBreakdown.explanation_language_code).in_(natives))
    ).all():
        models[(int(lemma_id), str(native))].append(str(made_by))
    for key, made in models.items():
        out[key] = (model in made, sorted(made))
    return out


def breakdown_candidates(session: Session, f: CardsFilter, *, rerun: bool) -> list[tuple[int, str, str]]:
    """(lemma_id, lemma language, explanation language)."""
    natives = native_languages(session, f)
    lemmas = _filtered_lemmas(session, f)
    stored = {} if rerun else breakdown_rows_by_pair(session, f, natives)
    level = _level_order(session, [cid for _, cid, _ in lemmas])
    lemmas.sort(key=lambda r: (level(r[1]), r[1], r[2], r[0]))
    return [
        (lemma_id, lang, native)
        for lemma_id, _cid, lang in lemmas
        for native in natives
        if native != lang and not stored.get((lemma_id, native), (False,))[0]
    ]


def count_breakdown_pairs(session: Session, f: CardsFilter) -> dict[tuple[str, str], dict[str, int]]:
    """(lemma language, native) -> {"total", "current", "older"} pairs, by SQL counts."""
    natives = native_languages(session, f)
    langs = lemma_languages(session, f)
    model = current_model("text")
    lemma_counts = dict(session.exec(
        select(func.lower(Lemma.language_code), func.count(Lemma.id))
        .where(*lemma_clauses(f), func.lower(Lemma.language_code).in_(langs))
        .group_by(func.lower(Lemma.language_code))
    ).all())
    native_col = func.lower(GrammarBreakdown.explanation_language_code)
    lang_col = func.lower(Lemma.language_code)
    per_pair = (
        select(
            lang_col.label("lang"),
            native_col.label("native"),
            GrammarBreakdown.lemma_id.label("lemma_id"),
            func.max(case((GrammarBreakdown.model == model, 1), else_=0)).label("is_current"),
        )
        .join(Lemma, Lemma.id == GrammarBreakdown.lemma_id)
        .where(*lemma_clauses(f), lang_col.in_(langs), native_col.in_(natives), native_col != lang_col)
        .group_by(lang_col, native_col, GrammarBreakdown.lemma_id)
        .subquery()
    )
    stored = session.exec(
        select(per_pair.c.lang, per_pair.c.native, func.count(), func.sum(per_pair.c.is_current))
        .group_by(per_pair.c.lang, per_pair.c.native)
    ).all()
    out: dict[tuple[str, str], dict[str, int]] = {}
    for lang, n in lemma_counts.items():
        for native in natives:
            if native != lang:
                out[(str(lang), native)] = {"total": int(n), "current": 0, "older": 0}
    for lang, native, with_rows, current in stored:
        cell = out.get((str(lang), str(native)))
        if cell is not None:
            cell["current"] = int(current or 0)
            cell["older"] = int(with_rows or 0) - cell["current"]
    return out


def candidates_for(session: Session, kind: JobKind, f: CardsFilter, *, rerun: bool) -> list[tuple]:
    if kind == "image":
        return image_candidates(session, f, rerun=rerun)
    if kind == "lemma":
        return lemma_candidates(session, f, rerun=rerun)
    return breakdown_candidates(session, f, rerun=rerun)
