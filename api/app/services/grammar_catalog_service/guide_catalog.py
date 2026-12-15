"""A pair's grammar catalog (its lesson list) on the Guides tab: which text model wrote it, and
which pairs still lack one.

A catalog is not versioned per text model the way lessons and quizzes are: a new one is a new
catalog generation, a different lesson list whose lessons and quizzes all start missing. Learners
already on the pair keep the generation they are pinned to (``UserGrammarCatalog``); new learners
get the newest. The nightly ``grammar_catalog`` job makes only missing catalogs; the Guides tab's
"Generate catalogs" button also remakes those of an older model (``catalog_queue(older=True)``):
missing first, then older, each by most users, then most reads.

States of a pair's latest generation: ``current`` (written by the current text model), ``older``
(by another one, or before ``grammar_catalog.llm_model`` was recorded), ``missing`` (none).
"""
from __future__ import annotations

from collections.abc import Iterable

from sqlalchemy import func, select
from sqlmodel import Session

from app.models.grammar_catalog import GrammarCatalog
from app.services.ai_model_service import current_model
from app.services.grammar_catalog_service.catalog_version import catalog_is_latest_generation
from app.services.grammar_catalog_service.guide_queue import GuideState
from app.services.grammar_catalog_service.pair import (
    format_grammar_pair_stem,
    list_user_language_pairs,
    rank_pairs_by_busyness,
)


def catalog_models(session: Session) -> dict[str, str | None]:
    """Pair stem -> the text model that wrote its latest catalog (None: not recorded)."""
    out: dict[str, str | None] = {}
    rows = session.exec(
        select(
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            func.max(GrammarCatalog.llm_model),
        )
        .where(catalog_is_latest_generation())
        .group_by(GrammarCatalog.native_language_code, GrammarCatalog.learning_language_code)
    ).all()
    for native, learning, llm in rows:
        out[format_grammar_pair_stem(str(native), str(learning))] = str(llm).strip() if llm else None
    return out


def catalog_state(stem: str, models: dict[str, str | None], model: str | None = None) -> GuideState:
    if stem not in models:
        return "missing"
    return "current" if models[stem] == (model or current_model("text")) else "older"


def catalog_queue(
    session: Session,
    *,
    natives: Iterable[str] = (),
    learnings: Iterable[str] = (),
    older: bool = False,
    model: str | None = None,
) -> list[str]:
    """Stems of the pairs some user has whose catalog is to make: those without one, then (with
    ``older``) those whose latest catalog another text model wrote; each by users, then reads."""
    models = catalog_models(session)
    current = model or current_model("text")
    native_codes = {c.strip().lower() for c in natives if c and c.strip()}
    learning_codes = {c.strip().lower() for c in learnings if c and c.strip()}
    pairs = [
        p for p in list_user_language_pairs(session)
        if (not native_codes or p.native in native_codes)
        and (not learning_codes or p.learning in learning_codes)
    ]
    ranked = rank_pairs_by_busyness(session, pairs)
    missing = [p.stem for p in ranked if p.stem not in models]
    if not older:
        return missing
    return missing + [p.stem for p in ranked if catalog_state(p.stem, models, current) == "older"]
