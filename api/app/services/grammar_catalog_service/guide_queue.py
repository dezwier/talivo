"""What the grammar lesson (article) and quiz generators make, and in which order.

The nightly ``grammar_articles`` and ``grammar_article_quiz`` crons and the Guides tab's generate
buttons list their work here, so a button and a night of the cron make the same things first (the
way ``admin_cards.priority`` does it for images, lemmas and breakdowns).

A catalog row (one lesson of the pair's latest catalog generation) has two states, from its
article versions (``article_versions.version_models``: {model: has a quiz}):

- lesson: ``current`` (the current text model wrote its article), ``older`` (only other models
  did), ``missing`` (no article yet);
- quiz: ``current`` (the current text model's article has its quiz), ``older`` (another version
  has one), ``missing`` (no quiz).

Candidates, made with the current text model:

- lesson: rows without the current model's article (missing, then made by an older model);
- quiz: rows whose quiz target (``article_versions.quiz_target``: the current model's article,
  else the one a "newest" user reads) has no quiz yet. A row without any article waits for its
  lesson.

Only pair+CEFR combos with users or article reads (``pair.ComboBusyness``). Order, most
significant first:

1. the earlier CEFR band: A1 before A2 before B1;
2. missing before made by an older model;
3. older: the oldest model first;
4. more users at the combo, then more reads;
5. pairs tied on all of that take turns: one lesson of each, then the next of each, so a run that
   stops at its maximum leaves them about equally far;
6. within a pair, by step.
"""
from __future__ import annotations

from collections import Counter, defaultdict
from collections.abc import Iterable, Mapping, Sequence
from dataclasses import dataclass
from typing import Any, Literal

from sqlalchemy import or_, select
from sqlmodel import Session

from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL, GrammarCatalog
from app.services.ai_model_service import admin_models, current_model
from app.services.grammar_catalog_service.article_versions import quiz_target, version_models
from app.services.grammar_catalog_service.catalog_version import catalog_is_latest_generation
from app.services.grammar_catalog_service.pair import (
    ComboBusyness,
    ComboKey,
    GrammarPair,
    combo_busyness_for_features,
    feature_combo_key,
)

GuideKind = Literal["lesson", "quiz"]
GuideState = Literal["current", "older", "missing"]
GUIDE_STATES: tuple[GuideState, ...] = ("current", "older", "missing")

_CEFR_RANK = {level: i for i, level in enumerate(("A1", "A2", "B1", "B2", "C1", "C2"))}


def fetch_rows(
    session: Session,
    *,
    pairs: Sequence[GrammarPair] | None = None,
    natives: Iterable[str] = (),
    learnings: Iterable[str] = (),
    generation: str | None = None,
) -> list[dict[str, Any]]:
    """Catalog rows of each pair's latest generation (or of ``generation``), as dicts with their
    article versions in ``versions`` ({model: has a quiz}). ``pairs`` None: every pair."""
    stmt = select(
        GrammarCatalog.id,
        GrammarCatalog.name,
        GrammarCatalog.description,
        GrammarCatalog.cefr,
        GrammarCatalog.step,
        GrammarCatalog.native_language_code,
        GrammarCatalog.learning_language_code,
        GrammarCatalog.model,
        GrammarCatalog.title,
        GrammarCatalog.text,
    )
    if pairs is not None:
        if not pairs:
            return []
        stmt = stmt.where(or_(*[
            (GrammarCatalog.native_language_code == p.native) & (GrammarCatalog.learning_language_code == p.learning)
            for p in pairs
        ]))
    native_codes = sorted({c.strip().lower() for c in natives if c and c.strip()})
    learning_codes = sorted({c.strip().lower() for c in learnings if c and c.strip()})
    if native_codes:
        stmt = stmt.where(GrammarCatalog.native_language_code.in_(native_codes))
    if learning_codes:
        stmt = stmt.where(GrammarCatalog.learning_language_code.in_(learning_codes))
    stmt = stmt.where(GrammarCatalog.model == generation) if generation else stmt.where(catalog_is_latest_generation())
    rows: list[dict[str, Any]] = []
    for fid, name, desc, cefr, step, native, learning, catalog_model, title, text in session.exec(stmt).all():
        rows.append({
            "id": int(fid),
            "name": str(name or "").strip(),
            "description": str(desc or "").strip(),
            "cefr": str(cefr or "").strip(),
            "step": int(step) if step is not None else None,
            "native_language_code": str(native or "").strip().lower(),
            "learning_language_code": str(learning or "").strip().lower(),
            "model": str(catalog_model or "").strip() or DEFAULT_GRAMMAR_GENERATION_MODEL,
            "title": str(title or "").strip(),
            "text": str(text or "").strip(),
        })
    attach_versions(session, rows)
    return rows


def attach_versions(session: Session, rows: list[dict[str, Any]]) -> None:
    """Set each row's ``versions`` ({model: has a quiz}) from its stored article versions."""
    models = version_models(session, [r["id"] for r in rows])
    for row in rows:
        row["versions"] = models.get(row["id"], {})


# --- States and candidates -------------------------------------------------------------------


def lesson_state(versions: Mapping[str, bool], model: str | None = None) -> GuideState:
    if (model or current_model("text")) in versions:
        return "current"
    return "older" if versions else "missing"


def quiz_state(versions: Mapping[str, bool], model: str | None = None) -> GuideState:
    if versions.get(model or current_model("text")):
        return "current"
    return "older" if any(versions.values()) else "missing"


def state_of(kind: GuideKind, versions: Mapping[str, bool], model: str | None = None) -> GuideState:
    return lesson_state(versions, model) if kind == "lesson" else quiz_state(versions, model)


def is_candidate(kind: GuideKind, versions: Mapping[str, bool], *, overwrite: bool = False) -> bool:
    """Whether generating ``kind`` makes something for a row with these versions."""
    if kind == "lesson":
        return overwrite or current_model("text") not in versions
    target = quiz_target(dict(versions))
    if target is None:
        return False  # no article yet: the lesson comes first
    return overwrite or not versions.get(target)


# --- Order -----------------------------------------------------------------------------------


def _cefr_rank(cefr: str) -> int:
    return _CEFR_RANK.get(str(cefr or "").strip().upper(), 99)


def _oldest_rank(versions: Mapping[str, Any], order: Sequence[str]) -> int:
    """The place of the newest model a row has in the admin's list (higher: older)."""
    places = [order.index(m) for m in versions if m in order]
    return min(places) if places else len(order)


def order_candidates(
    kind: GuideKind,
    rows: Sequence[Mapping[str, Any]],
    busyness: Mapping[ComboKey, ComboBusyness],
) -> list[dict[str, Any]]:
    """``rows`` (candidates) in the order to make them (module docstring)."""
    model = current_model("text")
    order = admin_models("text")

    def tier(row: Mapping[str, Any]) -> tuple:
        key = feature_combo_key(row)
        stats = busyness.get(key) or ComboBusyness(0, 0)
        versions = row.get("versions") or {}
        missing = state_of(kind, versions, model) == "missing"
        rank = 0 if missing else _oldest_rank(versions if kind == "lesson" else {m: q for m, q in versions.items() if q}, order)
        return (_cefr_rank(key[1]), 0 if missing else 1, -rank, -stats.users, -stats.reads)

    def within(row: Mapping[str, Any]) -> tuple:
        step = row.get("step")
        return (step is None, int(step or 0), str(row.get("name") or ""), int(row["id"]))

    turns: Counter[tuple] = Counter()
    keyed = []
    for row in sorted(rows, key=lambda r: (tier(r), feature_combo_key(r)[0], within(r))):
        t = tier(row)
        stem = feature_combo_key(row)[0]
        turn = turns[(t, stem)]
        turns[(t, stem)] += 1
        keyed.append(((t, turn, stem, within(row)), dict(row)))
    return [row for _key, row in sorted(keyed, key=lambda k: k[0])]


@dataclass
class GuidePlan:
    """One generator's work: its ordered candidates, the demand per combo, and what it skipped."""

    candidates: list[dict[str, Any]]
    busyness: dict[ComboKey, ComboBusyness]
    no_demand: int  # rows in combos with 0 users and 0 reads
    already: int  # rows with demand the generator has nothing to make for
    no_article: int  # quiz only: rows with demand that wait for their lesson


def plan(
    session: Session,
    kind: GuideKind,
    rows: Sequence[Mapping[str, Any]],
    *,
    overwrite: bool = False,
    cefr: Iterable[str] = (),
) -> GuidePlan:
    """What generating ``kind`` makes from ``rows`` (whole pairs: a learner's band depends on every
    band of the pair), in order. ``cefr``: only rows at these bands (empty: all)."""
    busyness = combo_busyness_for_features(session, rows)
    levels = {c.strip().upper() for c in cefr if c and c.strip()}
    picked: list[Mapping[str, Any]] = []
    no_demand = already = no_article = 0
    for row in rows:
        key = feature_combo_key(row)
        if levels and key[1] not in levels:
            continue
        if not (busyness.get(key) or ComboBusyness(0, 0)).has_demand:
            no_demand += 1
            continue
        versions = row.get("versions") or {}
        if is_candidate(kind, versions, overwrite=overwrite):
            picked.append(row)
        elif kind == "quiz" and not versions:
            no_article += 1
        else:
            already += 1
    return GuidePlan(order_candidates(kind, picked, busyness), busyness, no_demand, already, no_article)


# --- The Guides tab --------------------------------------------------------------------------


@dataclass
class ComboCoverage:
    """One pair+CEFR combo's lessons and quizzes by state, and what each button makes there."""

    lessons: dict[str, int]
    quizzes: dict[str, int]
    lessons_to_make: int = 0
    quizzes_to_make: int = 0


def combo_coverage(
    rows: Sequence[Mapping[str, Any]],
    busyness: Mapping[ComboKey, ComboBusyness],
    *,
    can_make: bool = True,
) -> dict[ComboKey, ComboCoverage]:
    """Per combo of ``rows`` (with ``versions``): states and candidates. ``can_make`` False (an
    older catalog generation, which nothing generates for): nothing to make."""
    model = current_model("text")
    out: dict[ComboKey, ComboCoverage] = defaultdict(
        lambda: ComboCoverage({s: 0 for s in GUIDE_STATES}, {s: 0 for s in GUIDE_STATES})
    )
    for row in rows:
        key = feature_combo_key(row)
        versions = row.get("versions") or {}
        cov = out[key]
        cov.lessons[lesson_state(versions, model)] += 1
        cov.quizzes[quiz_state(versions, model)] += 1
        if can_make and (busyness.get(key) or ComboBusyness(0, 0)).has_demand:
            cov.lessons_to_make += int(is_candidate("lesson", versions))
            cov.quizzes_to_make += int(is_candidate("quiz", versions))
    return dict(out)


def candidate_ids(
    session: Session,
    kind: GuideKind,
    *,
    natives: Iterable[str] = (),
    learnings: Iterable[str] = (),
    cefr: Iterable[str] = (),
) -> list[int]:
    """Catalog ids a Guides tab button makes under its filters, in order."""
    rows = fetch_rows(session, natives=natives, learnings=learnings)
    return [int(r["id"]) for r in plan(session, kind, rows, cefr=cefr).candidates]
