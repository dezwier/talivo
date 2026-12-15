"""A pair's grammar catalog (its lesson list) on the Guides tab: which text model wrote it, and
which pairs still lack one.

A catalog is not versioned per text model the way lessons and quizzes are: a new one is a new
catalog generation, a different lesson list whose lessons and quizzes all start missing. So only
missing catalogs are made (the nightly ``grammar_catalog`` job and the Guides tab's "Generate
catalogs" button): pairs some user has, without any catalog, most users first, then most reads.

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


def missing_catalog_pairs(
    session: Session,
    *,
    natives: Iterable[str] = (),
    learnings: Iterable[str] = (),
) -> list[str]:
    """Stems of the pairs some user has without any catalog, most users first, then most reads."""
    have = {
        format_grammar_pair_stem(str(n), str(t))
        for n, t in session.exec(
            select(GrammarCatalog.native_language_code, GrammarCatalog.learning_language_code).distinct()
        ).all()
    }
    native_codes = {c.strip().lower() for c in natives if c and c.strip()}
    learning_codes = {c.strip().lower() for c in learnings if c and c.strip()}
    pairs = [
        p for p in list_user_language_pairs(session)
        if p.stem not in have
        and (not native_codes or p.native in native_codes)
        and (not learning_codes or p.learning in learning_codes)
    ]
    return [p.stem for p in rank_pairs_by_busyness(session, pairs)]
