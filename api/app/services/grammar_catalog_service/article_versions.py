"""Grammar articles and their quizzes keep one version per AI text model.

- ``grammar_article`` (catalog row, model) holds one model's title, description and text,
  plus ``quiz_weight``: the quiz made from that article is the ``grammar_question`` rows of
  the catalog row with ``llm_model == model`` (None: grammar_article_quiz has not run for
  it). A quiz belongs to its article: its chapters point into that article's sections.
- Generating (grammar_articles cron, admin regenerate) stores or replaces only the
  generating model's version; older models' articles, quizzes and the answers on them stay.
- The grammar_catalog row's article columns (title, article_description, text,
  article_model, article_time_inserted, quiz_weight) mirror the newest stored version, so
  'has an article', catalog list titles and the name overlay across catalog generations
  keep reading one row. What a user reads (the article, its quiz, practice sessions) is
  picked per user here.
- Picking: the first model in the user's text model order (``ai_model_service``) with a
  version. When none of those models has one (an article by an LLM that is not on the
  admin's list), the newest version: an article never disappears. The quiz is the picked
  article's set when it has one, else the first quizzed version down the same order.
- A catalog row with article text but no version rows (only before migration 190, and in
  tests that seed the columns) counts as one version by its ``article_model`` (else
  gpt-5-mini), written as a real row on the first write.
"""
from __future__ import annotations

from datetime import datetime
from typing import Iterable, Optional, Sequence

from sqlmodel import Session, select

from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog, catalog_has_article
from app.services.ai_model_service import (
    LEGACY_MODEL,
    admin_models,
    current_model,
    pick_version,
)

_DATETIME_MIN = datetime(1970, 1, 1)
_CHUNK = 1000


def generating_model(reported: Optional[str] = None) -> str:
    """The model a new article or quiz is stored under: what the LLM reported, else the current one."""
    return str(reported or "").strip() or current_model("text")


def _implicit_version(catalog: GrammarCatalog) -> GrammarArticle:
    return GrammarArticle(
        grammar_catalog_id=int(catalog.id or 0),
        model=str(catalog.article_model or "").strip() or LEGACY_MODEL,
        title=str(catalog.title or ""),
        article_description=str(catalog.article_description or ""),
        text=str(catalog.text or ""),
        quiz_weight=catalog.quiz_weight,
        created_at=catalog.article_time_inserted or catalog.time_inserted or _DATETIME_MIN,
    )


def versions_for(session: Session, catalogs: Iterable[GrammarCatalog]) -> dict[int, list[GrammarArticle]]:
    """Catalog id -> its article versions (one query per 1000 rows)."""
    rows = {int(c.id): c for c in catalogs if c is not None and c.id is not None}
    ids = sorted(rows)
    out: dict[int, list[GrammarArticle]] = {}
    for start in range(0, len(ids), _CHUNK):
        for version in session.exec(
            select(GrammarArticle).where(GrammarArticle.grammar_catalog_id.in_(ids[start:start + _CHUNK]))
        ).all():
            out.setdefault(int(version.grammar_catalog_id), []).append(version)
    for cid, catalog in rows.items():
        if cid not in out and catalog_has_article(catalog):
            out[cid] = [_implicit_version(catalog)]
    return out


def versions_of(session: Session, catalog: GrammarCatalog) -> list[GrammarArticle]:
    return versions_for(session, [catalog]).get(int(catalog.id or 0), [])


def _newest(versions: Sequence[GrammarArticle]) -> Optional[GrammarArticle]:
    if not versions:
        return None
    return max(versions, key=lambda v: (v.created_at or _DATETIME_MIN, v.model))


def pick_article(versions: Sequence[GrammarArticle], order: Sequence[str]) -> Optional[GrammarArticle]:
    """The article version a user with this text model ``order`` reads."""
    return pick_version(versions, order) or _newest(versions)


def pick_quiz(versions: Sequence[GrammarArticle], order: Sequence[str]) -> Optional[GrammarArticle]:
    """The version whose quiz a user with this ``order`` gets (None: no quiz yet)."""
    article = pick_article(versions, order)
    if article is not None and article.quiz_weight is not None:
        return article
    quizzed = [v for v in versions if v.quiz_weight is not None]
    return pick_version(quizzed, order) or _newest(quizzed)


def practice_model(versions: Sequence[GrammarArticle], order: Sequence[str]) -> Optional[str]:
    """The question set practice draws from and tops up: the quiz's, else the article's."""
    version = pick_quiz(versions, order) or pick_article(versions, order)
    return version.model if version is not None else None


def default_order() -> list[str]:
    """The text model order of a user on "newest"."""
    return admin_models("text")


def set_model(session: Session, catalog: GrammarCatalog, order: Optional[Sequence[str]] = None) -> Optional[str]:
    """``practice_model`` of one catalog row (default order: newest)."""
    return practice_model(versions_of(session, catalog), order if order is not None else default_order())


def version_models(session: Session, catalog_ids: Iterable[int]) -> dict[int, dict[str, bool]]:
    """Catalog id -> {model: has a quiz} of its article versions, without loading texts
    (the crons' queues)."""
    ids = sorted({int(i) for i in catalog_ids if i is not None})
    out: dict[int, dict[str, bool]] = {}
    for start in range(0, len(ids), _CHUNK):
        chunk = ids[start:start + _CHUNK]
        for cid, model, weight in session.exec(
            select(GrammarArticle.grammar_catalog_id, GrammarArticle.model, GrammarArticle.quiz_weight)
            .where(GrammarArticle.grammar_catalog_id.in_(chunk))
        ).all():
            out.setdefault(int(cid), {})[str(model)] = weight is not None
        missing = [cid for cid in chunk if cid not in out]
        if missing:
            for cid, model, text, weight in session.exec(
                select(GrammarCatalog.id, GrammarCatalog.article_model, GrammarCatalog.text, GrammarCatalog.quiz_weight)
                .where(GrammarCatalog.id.in_(missing))
            ).all():
                if str(text or "").strip():
                    out[int(cid)] = {str(model or "").strip() or LEGACY_MODEL: weight is not None}
    return out


def quiz_target(models: dict[str, bool], order: Optional[Sequence[str]] = None) -> Optional[str]:
    """Which article version grammar_article_quiz writes a quiz for: the current text model's
    when it has one, else the one a "newest" user reads (``models``: ``version_models``)."""
    if not models:
        return None
    current = current_model("text")
    if current in models:
        return current
    names = sorted(models)
    return pick_version(names, order if order is not None else default_order(), model_of=lambda m: m) or names[0]


# --- Writing ---------------------------------------------------------------------------------


def _materialize_implicit(session: Session, catalog: GrammarCatalog) -> None:
    """Turn article columns without version rows into a real version (see module docstring)."""
    if catalog.id is None or not catalog_has_article(catalog):
        return
    has_rows = session.exec(
        select(GrammarArticle.model).where(GrammarArticle.grammar_catalog_id == int(catalog.id)).limit(1)
    ).first()
    if has_rows is None:
        session.add(_implicit_version(catalog))
        session.flush()


def ensure_version(session: Session, catalog: GrammarCatalog, model: str) -> Optional[GrammarArticle]:
    """The stored version of ``model`` (an implicit one becomes a row first); None when absent."""
    _materialize_implicit(session, catalog)
    return session.get(GrammarArticle, (int(catalog.id or 0), model))


def sync_catalog_mirror(session: Session, catalog: GrammarCatalog) -> None:
    """Copy the newest stored version onto the catalog row's article columns."""
    rows = list(
        session.exec(select(GrammarArticle).where(GrammarArticle.grammar_catalog_id == int(catalog.id or 0))).all()
    )
    newest = _newest(rows)
    if newest is None:
        return
    catalog.title = newest.title
    catalog.article_description = newest.article_description
    catalog.text = newest.text
    catalog.article_model = newest.model
    catalog.article_time_inserted = newest.created_at
    catalog.quiz_weight = newest.quiz_weight
    session.add(catalog)


def store_article(
    session: Session,
    catalog: GrammarCatalog,
    model: str,
    *,
    title: str,
    description: str,
    text: str,
) -> tuple[GrammarArticle, bool]:
    """Save ``model``'s article, replacing only that model's. Returns (version, replaced).
    A replaced version keeps its quiz; callers that need a fresh quiz clear it. Caller commits."""
    if catalog.id is None:
        raise ValueError("catalog must be persisted before storing an article")
    _materialize_implicit(session, catalog)
    version = session.get(GrammarArticle, (int(catalog.id), model))
    replaced = version is not None
    if version is None:
        version = GrammarArticle(grammar_catalog_id=int(catalog.id), model=model, title="", article_description="", text="")
    version.title = title
    version.article_description = description
    version.text = text
    version.created_at = datetime.utcnow()
    session.add(version)
    session.flush()
    sync_catalog_mirror(session, catalog)
    return version, replaced


def set_quiz_weight(session: Session, catalog: GrammarCatalog, model: str, weight: Optional[str]) -> None:
    """Record (or with None, clear) that ``model``'s quiz has run. Caller commits."""
    version = ensure_version(session, catalog, model)
    if version is None:
        return
    version.quiz_weight = weight
    session.add(version)
    session.flush()
    sync_catalog_mirror(session, catalog)
