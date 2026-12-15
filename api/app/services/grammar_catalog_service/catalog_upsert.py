"""Upsert grammar catalog rows for one native–learning pair.

Shared by the YAML import job and the catalog-generation cron: both
should call ``upsert_catalog_for_pair`` instead of writing table rows ad hoc.
"""
from __future__ import annotations

from datetime import datetime

from sqlalchemy import delete, func
from sqlmodel import Session, select

from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL, GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.language import Language
from app.models.user_grammar import UserGrammar
from app.models.user_grammar_read_event import UserGrammarReadEvent
from app.services.grammar_catalog_service.pair import GrammarPair
from app.services.grammar_catalog_service.quiz_store import _delete_questions_for_catalog_ids

CatalogEntry = tuple[int, str, str, str, str]


def _resolve_model(model: str | None) -> str:
    if model is not None and str(model).strip():
        return str(model).strip()
    return DEFAULT_GRAMMAR_GENERATION_MODEL


def count_catalog_for_pair(
    session: Session,
    pair: GrammarPair,
    *,
    model: str | None = None,
) -> int:
    stmt = (
        select(func.count())
        .select_from(GrammarCatalog)
        .where(GrammarCatalog.native_language_code == pair.native)
        .where(GrammarCatalog.learning_language_code == pair.learning)
    )
    if model:
        stmt = stmt.where(GrammarCatalog.model == model)
    row = session.exec(stmt).one()
    try:
        val = row[0]  # type: ignore[index]
    except (TypeError, KeyError):
        val = row
    return int(val)


def ensure_pair_languages(session: Session, pair: GrammarPair) -> None:
    """Raise ValueError if native or learning is missing from ``languages``."""
    missing: list[str] = []
    if session.get(Language, pair.native) is None:
        missing.append(pair.native)
    if session.get(Language, pair.learning) is None:
        missing.append(pair.learning)
    if missing:
        raise ValueError(
            f"language code(s) {missing} not in languages table (pair {pair.stem})"
        )


def _pair_model_rows(
    session: Session,
    pair: GrammarPair,
    model: str,
) -> list[GrammarCatalog]:
    stmt = select(GrammarCatalog).where(
        GrammarCatalog.native_language_code == pair.native,
        GrammarCatalog.learning_language_code == pair.learning,
        GrammarCatalog.model == model,
    )
    return list(session.exec(stmt).all())


def _generation_time(rows: list[GrammarCatalog]) -> datetime:
    times = [r.time_inserted for r in rows if r.time_inserted is not None]
    return min(times) if times else datetime.utcnow()


def _delete_catalog_for_pair(
    session: Session,
    pair: GrammarPair,
    *,
    model: str,
) -> None:
    """Drop catalog rows for a pair+model, including articles and FK dependents."""
    catalog_ids = [
        int(row.id)
        for row in _pair_model_rows(session, pair, model)
        if row.id is not None
    ]
    if not catalog_ids:
        return
    _delete_questions_for_catalog_ids(session, catalog_ids)
    session.exec(delete(GrammarArticle).where(GrammarArticle.grammar_catalog_id.in_(catalog_ids)))
    session.exec(
        delete(UserGrammarReadEvent).where(
            UserGrammarReadEvent.grammar_catalog_id.in_(catalog_ids)
        )
    )
    session.exec(
        delete(UserGrammar).where(UserGrammar.grammar_catalog_id.in_(catalog_ids))
    )
    session.exec(
        delete(GrammarCatalogLemma).where(
            GrammarCatalogLemma.grammar_catalog_id.in_(catalog_ids)
        )
    )
    session.exec(
        delete(GrammarCatalog).where(
            GrammarCatalog.native_language_code == pair.native,
            GrammarCatalog.learning_language_code == pair.learning,
            GrammarCatalog.model == model,
        )
    )


def upsert_catalog_for_pair(
    session: Session,
    pair: GrammarPair,
    entries: list[CatalogEntry],
    *,
    overwrite: bool = False,
    model: str | None = None,
    llm_model: str | None = None,
) -> tuple[str, int]:
    """Insert or sync catalog rows for one pair and model.

    ``llm_model``: the text model that wrote ``entries``, stored on the rows it adds.

    ``entries`` are ``(step, name, description, example, cefr)``.
    ``overwrite`` replaces only this pair+model: articles, lemma tags, and user
    article progress for those rows are deleted with the old catalog rows.
    Other models for the pair are left intact.
    """
    ensure_pair_languages(session, pair)
    model_name = _resolve_model(model)
    existing_rows = _pair_model_rows(session, pair, model_name)
    existing = len(existing_rows)
    generation_time = _generation_time(existing_rows)

    if existing > 0 and overwrite:
        _delete_catalog_for_pair(session, pair, model=model_name)
        session.commit()
        session.expunge_all()

    if existing == 0 or overwrite:
        for step, name, description, example, cefr in entries:
            session.add(
                GrammarCatalog(
                    native_language_code=pair.native,
                    learning_language_code=pair.learning,
                    name=name,
                    step=step,
                    description=description,
                    example=example,
                    cefr=cefr,
                    model=model_name,
                    llm_model=llm_model,
                    time_inserted=generation_time,
                )
            )
        session.commit()
        return ("imported", len(entries))

    existing_by_name: dict[str, GrammarCatalog] = {
        r.name: r for r in existing_rows if r.name is not None
    }

    inserted = 0
    for step, name, description, example, cefr in entries:
        row = existing_by_name.get(name)
        if row is None:
            session.add(
                GrammarCatalog(
                    native_language_code=pair.native,
                    learning_language_code=pair.learning,
                    name=name,
                    step=step,
                    description=description,
                    example=example,
                    cefr=cefr,
                    model=model_name,
                    llm_model=llm_model,
                    time_inserted=generation_time,
                )
            )
            inserted += 1
        else:
            row.step = step
            row.description = description
            row.example = example
            row.cefr = cefr

    session.commit()
    return ("synced", inserted)
