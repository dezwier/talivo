"""Catalog generation (model) helpers: latest, pin, overlay, onboard."""

from __future__ import annotations

from datetime import datetime

from sqlalchemy import and_, exists, func
from sqlmodel import Session, select

from app.models.grammar_catalog import GrammarCatalog, catalog_has_article
from app.models.user_grammar import UserGrammar
from app.models.user_grammar_catalog import UserGrammarCatalog
from app.models.user_grammar_read_event import UserGrammarReadEvent

_DATETIME_MIN = datetime(1970, 1, 1)

__all__ = [
    "article_source_for_catalog",
    "catalog_is_latest_generation",
    "catalog_models_for_pair",
    "ensure_user_catalog_pin",
    "latest_catalog_model_for_pair",
    "onboard_user_catalog",
    "overlay_article_by_name",
]


def latest_catalog_model_for_pair(
    session: Session,
    *,
    native_language_code: str,
    learning_language_code: str,
) -> str | None:
    """Model of the newest catalog row for a pair (`max(time_inserted)`)."""
    native = native_language_code.strip().lower()
    learning = learning_language_code.strip().lower()
    row = session.exec(
        select(GrammarCatalog.model)
        .where(GrammarCatalog.native_language_code == native)
        .where(GrammarCatalog.learning_language_code == learning)
        .order_by(GrammarCatalog.time_inserted.desc(), GrammarCatalog.id.desc())
        .limit(1)
    ).first()
    if row is None:
        return None
    if isinstance(row, str):
        return row
    return str(row)


def catalog_models_for_pair(
    session: Session,
    *,
    native_language_code: str,
    learning_language_code: str,
) -> list[str]:
    """Distinct catalog models for a pair, newest generation first."""
    native = native_language_code.strip().lower()
    learning = learning_language_code.strip().lower()
    newest = func.max(GrammarCatalog.time_inserted)
    rows = session.exec(
        select(GrammarCatalog.model, newest)
        .where(GrammarCatalog.native_language_code == native)
        .where(GrammarCatalog.learning_language_code == learning)
        .group_by(GrammarCatalog.model)
        .order_by(newest.desc(), GrammarCatalog.model.asc())
    ).all()
    models: list[str] = []
    for row in rows:
        raw = row[0] if not isinstance(row, str) else row
        model = str(raw or "").strip()
        if model and model not in models:
            models.append(model)
    return models


def catalog_is_latest_generation():
    """SQLAlchemy EXISTS: this catalog row's model is latest for its pair."""
    max_ts = (
        select(
            GrammarCatalog.native_language_code.label("n"),
            GrammarCatalog.learning_language_code.label("l"),
            func.max(GrammarCatalog.time_inserted).label("t"),
        )
        .group_by(
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
        )
        .subquery()
    )
    latest = (
        select(
            GrammarCatalog.native_language_code.label("n"),
            GrammarCatalog.learning_language_code.label("l"),
            GrammarCatalog.model.label("m"),
        )
        .join(
            max_ts,
            and_(
                GrammarCatalog.native_language_code == max_ts.c.n,
                GrammarCatalog.learning_language_code == max_ts.c.l,
                GrammarCatalog.time_inserted == max_ts.c.t,
            ),
        )
        .distinct()
        .subquery()
    )
    return exists(
        select(1)
        .select_from(latest)
        .where(latest.c.n == GrammarCatalog.native_language_code)
        .where(latest.c.l == GrammarCatalog.learning_language_code)
        .where(latest.c.m == GrammarCatalog.model)
    )


def ensure_user_catalog_pin(
    session: Session,
    *,
    user_id: int,
    native_language_code: str,
    learning_language_code: str,
) -> UserGrammarCatalog | None:
    """Return the user's pin, creating it at the latest model on first fetch."""
    native = native_language_code.strip().lower()
    learning = learning_language_code.strip().lower()
    pin = session.exec(
        select(UserGrammarCatalog).where(
            UserGrammarCatalog.user_id == user_id,
            UserGrammarCatalog.native_language_code == native,
            UserGrammarCatalog.learning_language_code == learning,
        )
    ).first()
    if pin is not None:
        return pin
    latest = latest_catalog_model_for_pair(
        session,
        native_language_code=native,
        learning_language_code=learning,
    )
    if latest is None:
        return None
    pin = UserGrammarCatalog(
        user_id=user_id,
        native_language_code=native,
        learning_language_code=learning,
        model=latest,
        time_inserted=datetime.utcnow(),
    )
    session.add(pin)
    session.flush()
    return pin


def article_source_for_catalog(
    session: Session,
    catalog: GrammarCatalog,
) -> GrammarCatalog:
    """Latest article body for this feature name, else the requested row."""
    native = str(catalog.native_language_code or "").strip().lower()
    learning = str(catalog.learning_language_code or "").strip().lower()
    name = str(catalog.name or "")
    siblings = list(
        session.exec(
            select(GrammarCatalog).where(
                GrammarCatalog.native_language_code == native,
                GrammarCatalog.learning_language_code == learning,
                GrammarCatalog.name == name,
            )
        ).all()
    )
    with_article = [row for row in siblings if catalog_has_article(row)]
    if not with_article:
        return catalog
    return max(
        with_article,
        key=lambda row: (
            row.article_time_inserted or _DATETIME_MIN,
            row.time_inserted or _DATETIME_MIN,
            int(row.id or 0),
        ),
    )


def overlay_article_by_name(
    session: Session,
    *,
    native_language_code: str,
    learning_language_code: str,
    names: list[str],
) -> dict[str, GrammarCatalog]:
    """Best article-bearing row per feature name for a pair."""
    if not names:
        return {}
    native = native_language_code.strip().lower()
    learning = learning_language_code.strip().lower()
    rows = list(
        session.exec(
            select(GrammarCatalog).where(
                GrammarCatalog.native_language_code == native,
                GrammarCatalog.learning_language_code == learning,
                GrammarCatalog.name.in_(names),
            )
        ).all()
    )
    best: dict[str, GrammarCatalog] = {}
    for row in rows:
        if not catalog_has_article(row):
            continue
        current = best.get(row.name)
        if current is None or (
            row.article_time_inserted or _DATETIME_MIN,
            row.time_inserted or _DATETIME_MIN,
            int(row.id or 0),
        ) > (
            current.article_time_inserted or _DATETIME_MIN,
            current.time_inserted or _DATETIME_MIN,
            int(current.id or 0),
        ):
            best[row.name] = row
    return best


def onboard_user_catalog(
    session: Session,
    *,
    user_id: int,
    native_language_code: str,
    learning_language_code: str,
    model: str | None = None,
) -> UserGrammarCatalog:
    """Pin the user to a catalog model (latest if omitted) and remap progress by name."""
    native = native_language_code.strip().lower()
    learning = learning_language_code.strip().lower()
    available = catalog_models_for_pair(
        session,
        native_language_code=native,
        learning_language_code=learning,
    )
    if not available:
        raise ValueError("Grammar catalog not found")
    target = (model or "").strip()
    if not target:
        target = latest_catalog_model_for_pair(
            session,
            native_language_code=native,
            learning_language_code=learning,
        ) or available[0]
    if target not in available:
        raise ValueError("Grammar catalog not found")
    pin = session.exec(
        select(UserGrammarCatalog).where(
            UserGrammarCatalog.user_id == user_id,
            UserGrammarCatalog.native_language_code == native,
            UserGrammarCatalog.learning_language_code == learning,
        )
    ).first()
    for old_model in available:
        if old_model == target:
            continue
        _remap_progress_by_name(
            session,
            user_id=user_id,
            native_language_code=native,
            learning_language_code=learning,
            old_model=old_model,
            new_model=target,
        )
    now = datetime.utcnow()
    if pin is None:
        pin = UserGrammarCatalog(
            user_id=user_id,
            native_language_code=native,
            learning_language_code=learning,
            model=target,
            time_inserted=now,
        )
        session.add(pin)
    else:
        pin.model = target
        pin.time_inserted = now
        session.add(pin)
    session.flush()
    return pin


def _remap_progress_by_name(
    session: Session,
    *,
    user_id: int,
    native_language_code: str,
    learning_language_code: str,
    old_model: str,
    new_model: str,
) -> None:
    old_rows = list(
        session.exec(
            select(GrammarCatalog).where(
                GrammarCatalog.native_language_code == native_language_code,
                GrammarCatalog.learning_language_code == learning_language_code,
                GrammarCatalog.model == old_model,
            )
        ).all()
    )
    new_rows = list(
        session.exec(
            select(GrammarCatalog).where(
                GrammarCatalog.native_language_code == native_language_code,
                GrammarCatalog.learning_language_code == learning_language_code,
                GrammarCatalog.model == new_model,
            )
        ).all()
    )
    old_ids = [int(r.id) for r in old_rows if r.id is not None]
    name_to_new_id = {
        r.name: int(r.id) for r in new_rows if r.id is not None
    }
    old_id_to_name = {
        int(r.id): r.name for r in old_rows if r.id is not None
    }
    if not old_ids:
        return

    new_ids = set(name_to_new_id.values())
    existing_new: list[UserGrammar] = []
    if new_ids:
        existing_new = list(
            session.exec(
                select(UserGrammar).where(
                    UserGrammar.user_id == user_id,
                    UserGrammar.grammar_catalog_id.in_(new_ids),
                )
            ).all()
        )
    new_ug_by_catalog_id = {
        int(row.grammar_catalog_id): row for row in existing_new
    }

    old_ug_rows = list(
        session.exec(
            select(UserGrammar).where(
                UserGrammar.user_id == user_id,
                UserGrammar.grammar_catalog_id.in_(old_ids),
            )
        ).all()
    )
    for old_ug in old_ug_rows:
        name = old_id_to_name.get(int(old_ug.grammar_catalog_id))
        new_id = name_to_new_id.get(name) if name is not None else None
        if new_id is None:
            continue
        existing = new_ug_by_catalog_id.get(new_id)
        if existing is not None and existing.id != old_ug.id:
            existing.is_favorite = bool(existing.is_favorite or old_ug.is_favorite)
            existing.is_read = bool(existing.is_read or old_ug.is_read)
            existing.total_read_seconds = max(
                int(existing.total_read_seconds or 0),
                int(old_ug.total_read_seconds or 0),
            )
            if existing.session_started_at is None:
                existing.session_started_at = old_ug.session_started_at
            session.add(existing)
            session.delete(old_ug)
        else:
            old_ug.grammar_catalog_id = new_id
            session.add(old_ug)
            new_ug_by_catalog_id[new_id] = old_ug

    events = list(
        session.exec(
            select(UserGrammarReadEvent).where(
                UserGrammarReadEvent.user_id == user_id,
                UserGrammarReadEvent.grammar_catalog_id.in_(old_ids),
            )
        ).all()
    )
    for event in events:
        name = old_id_to_name.get(int(event.grammar_catalog_id))
        new_id = name_to_new_id.get(name) if name is not None else None
        if new_id is None:
            continue
        event.grammar_catalog_id = new_id
        session.add(event)
    session.flush()
