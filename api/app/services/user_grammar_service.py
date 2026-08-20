"""
Logic for grammar article reading segments and user_grammar row updates.
"""
from __future__ import annotations

from datetime import datetime
from typing import Optional, Tuple

from sqlmodel import Session, select

from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.models.user_grammar import UserGrammar
from app.models.user_grammar_read_event import UserGrammarReadEvent

# Total completed read time needed to count as "read" in the catalog.
GRAMMAR_ARTICLE_READ_SECONDS = 30
# Cap a single segment (and stale orphan flush) so runaway rows cannot add huge deltas.
GRAMMAR_READ_SEGMENT_CAP_SECONDS = 900  # 15 minutes


def _utc_now() -> datetime:
    return datetime.utcnow()


def _capped_delta_seconds(started_at: datetime, end: datetime, cap: int) -> int:
    raw = (end - started_at).total_seconds()
    if raw < 0:
        return 0
    return int(min(raw, cap))


def article_read_from_row(row: UserGrammar) -> bool:
    return row.total_read_seconds >= GRAMMAR_ARTICLE_READ_SECONDS


def _learning_language_for_article(session: Session, article: GrammarArticle) -> str:
    """Target/learning language (grammar_catalog.learning_language_code), not article locale."""
    catalog = session.get(GrammarCatalog, article.grammar_catalog_id)
    if catalog is not None and catalog.learning_language_code:
        return str(catalog.learning_language_code).strip().lower()
    return str(article.language_code or "").strip().lower()


def _append_read_event(
    session: Session,
    *,
    user_id: int,
    grammar_article_id: int,
    learning_language: str,
    started_at: datetime,
    ended_at: datetime,
    duration_seconds: int,
) -> None:
    if duration_seconds <= 0:
        return
    session.add(
        UserGrammarReadEvent(
            user_id=user_id,
            grammar_article_id=grammar_article_id,
            learning_language=learning_language,
            started_at=started_at,
            ended_at=ended_at,
            duration_seconds=duration_seconds,
            created_at=ended_at,
        )
    )


def reading_start(
    session: Session,
    *,
    user_id: int,
    grammar_article_id: int,
) -> Tuple[UserGrammar, bool]:
    """
    Begin or continue a reading segment. Flushes a stale session_started_at if present.
    Returns (row, created).
    """
    article = session.get(GrammarArticle, grammar_article_id)
    if article is None:
        raise ValueError("Grammar article not found")

    row = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_article_id == grammar_article_id,
        )
    ).first()
    now = _utc_now()
    created = False
    if row is None:
        row = UserGrammar(
            user_id=user_id,
            grammar_article_id=grammar_article_id,
            is_favorite=False,
            total_read_seconds=0,
            session_started_at=now,
            created_at=now,
            updated_at=now,
        )
        session.add(row)
        created = True
    else:
        if row.session_started_at is not None:
            prev_started_at = row.session_started_at
            delta = _capped_delta_seconds(
                prev_started_at,
                now,
                GRAMMAR_READ_SEGMENT_CAP_SECONDS,
            )
            row.total_read_seconds += delta
            _append_read_event(
                session,
                user_id=user_id,
                grammar_article_id=grammar_article_id,
                learning_language=_learning_language_for_article(session, article),
                started_at=prev_started_at,
                ended_at=now,
                duration_seconds=delta,
            )
        row.session_started_at = now
        row.updated_at = now
        session.add(row)
    session.commit()
    session.refresh(row)
    return row, created


def reading_stop(
    session: Session,
    *,
    user_id: int,
    grammar_article_id: int,
) -> Optional[UserGrammar]:
    """End the current segment; idempotent. Returns None if no user_grammar row exists."""
    row = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_article_id == grammar_article_id,
        )
    ).first()
    now = _utc_now()
    if row is None:
        return None

    if row.session_started_at is None:
        return row

    delta = _capped_delta_seconds(
        row.session_started_at,
        now,
        GRAMMAR_READ_SEGMENT_CAP_SECONDS,
    )
    article = session.get(GrammarArticle, grammar_article_id)
    if article is None:
        raise ValueError("Grammar article not found")
    row.total_read_seconds += delta
    _append_read_event(
        session,
        user_id=user_id,
        grammar_article_id=grammar_article_id,
        learning_language=_learning_language_for_article(session, article),
        started_at=row.session_started_at,
        ended_at=now,
        duration_seconds=delta,
    )
    row.session_started_at = None
    row.updated_at = now
    session.add(row)
    session.commit()
    session.refresh(row)
    return row


def set_article_read(
    session: Session,
    *,
    user_id: int,
    grammar_article_id: int,
    is_read: bool,
) -> Optional[UserGrammar]:
    """
    Force read/unread for catalog UI. Read means total_read_seconds >= threshold.
    When marking unread, clears accumulated time and any open segment.
    Returns None if marking unread and no user_grammar row existed.
    """
    article = session.get(GrammarArticle, grammar_article_id)
    if article is None:
        raise ValueError("Grammar article not found")

    row = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_article_id == grammar_article_id,
        )
    ).first()
    now = _utc_now()

    if not is_read:
        if row is None:
            return None
        row.total_read_seconds = 0
        row.session_started_at = None
        row.updated_at = now
        session.add(row)
        session.commit()
        session.refresh(row)
        return row

    if row is None:
        row = UserGrammar(
            user_id=user_id,
            grammar_article_id=grammar_article_id,
            is_favorite=False,
            total_read_seconds=GRAMMAR_ARTICLE_READ_SECONDS,
            session_started_at=None,
            created_at=now,
            updated_at=now,
        )
        session.add(row)
    else:
        if row.session_started_at is not None:
            delta = _capped_delta_seconds(
                row.session_started_at,
                now,
                GRAMMAR_READ_SEGMENT_CAP_SECONDS,
            )
            row.total_read_seconds += delta
            row.session_started_at = None
        if row.total_read_seconds < GRAMMAR_ARTICLE_READ_SECONDS:
            row.total_read_seconds = GRAMMAR_ARTICLE_READ_SECONDS
        row.updated_at = now
        session.add(row)
    session.commit()
    session.refresh(row)
    return row


def set_favorite(
    session: Session,
    *,
    user_id: int,
    grammar_article_id: int,
    is_favorite: bool,
) -> UserGrammar:
    article = session.get(GrammarArticle, grammar_article_id)
    if article is None:
        raise ValueError("Grammar article not found")

    row = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_article_id == grammar_article_id,
        )
    ).first()
    now = _utc_now()
    if row is None:
        row = UserGrammar(
            user_id=user_id,
            grammar_article_id=grammar_article_id,
            is_favorite=is_favorite,
            total_read_seconds=0,
            session_started_at=None,
            created_at=now,
            updated_at=now,
        )
        session.add(row)
    else:
        row.is_favorite = is_favorite
        row.updated_at = now
        session.add(row)
    session.commit()
    session.refresh(row)
    return row


def user_grammar_map_for_articles(
    session: Session,
    *,
    user_id: int,
    grammar_article_ids: list[int],
) -> dict[int, UserGrammar]:
    if not grammar_article_ids:
        return {}
    rows = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_article_id.in_(grammar_article_ids),
        )
    ).all()
    return {int(r.grammar_article_id): r for r in rows}
