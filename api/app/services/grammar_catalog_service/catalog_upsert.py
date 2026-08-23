"""Upsert grammar catalog rows for one native–learning pair.

Shared by the YAML import job and the catalog-generation cron: both
should call ``upsert_catalog_for_pair`` instead of writing table rows ad hoc.
"""
from __future__ import annotations

from sqlalchemy import delete, func
from sqlmodel import Session, select

from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.language import Language
from app.models.user_grammar import UserGrammar
from app.models.user_grammar_read_event import UserGrammarReadEvent
from app.services.grammar_catalog_service.pair import GrammarPair
from app.services.grammar_catalog_service.quiz import _delete_questions_for_catalog_ids

CatalogEntry = tuple[int, str, str, str, str]


def count_catalog_for_pair(session: Session, pair: GrammarPair) -> int:
    stmt = (
        select(func.count())
        .select_from(GrammarCatalog)
        .where(GrammarCatalog.native_language_code == pair.native)
        .where(GrammarCatalog.learning_language_code == pair.learning)
    )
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


def _delete_catalog_for_pair(session: Session, pair: GrammarPair) -> None:
    """Drop catalog rows for a pair, including articles and FK dependents.

    Articles live on ``grammar_catalog`` (title/text). Tags and per-user
    read/favorite rows must go first or Postgres rejects the catalog DELETE.
    """
    catalog_ids = list(
        session.exec(
            select(GrammarCatalog.id).where(
                GrammarCatalog.native_language_code == pair.native,
                GrammarCatalog.learning_language_code == pair.learning,
            )
        ).all()
    )
    if not catalog_ids:
        return
    _delete_questions_for_catalog_ids(session, [int(cid) for cid in catalog_ids if cid is not None])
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
        )
    )


def upsert_catalog_for_pair(
    session: Session,
    pair: GrammarPair,
    entries: list[CatalogEntry],
    *,
    overwrite: bool = False,
) -> tuple[str, int]:
    """Insert or sync catalog rows for one pair.

    ``entries`` are ``(step, name, description, example, cefr)``.
    ``description`` is native-language text about the learning-language feature.

    Returns ``(status, rows_inserted)`` where status is
    ``imported`` (fresh or overwrite insert) or ``synced`` (update + insert).
    ``overwrite`` replaces the pair: articles, lemma tags, and user article
    progress are deleted with the old catalog rows.
    """
    ensure_pair_languages(session, pair)
    existing = count_catalog_for_pair(session, pair)

    if existing > 0 and overwrite:
        _delete_catalog_for_pair(session, pair)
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
                )
            )
        session.commit()
        return ("imported", len(entries))

    existing_stmt = select(GrammarCatalog).where(
        GrammarCatalog.native_language_code == pair.native,
        GrammarCatalog.learning_language_code == pair.learning,
    )
    existing_rows = list(session.scalars(existing_stmt))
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
