"""
Logic for grammar article reading segments and user_grammar row updates.
"""
from __future__ import annotations

from datetime import datetime, timedelta
from typing import Optional, Tuple

from sqlmodel import Session, func, select

from app.models.grammar_catalog import GrammarCatalog, catalog_has_article
from app.models.grammar_question import GrammarQuestion
from app.models.user_grammar import UserGrammar
from app.models.user_grammar_question import UserGrammarQuestion
from app.models.user_grammar_read_event import UserGrammarReadEvent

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
    return bool(row.is_read)


def _require_catalog_article(session: Session, grammar_catalog_id: int) -> GrammarCatalog:
    from app.services.grammar_catalog_service.catalog_version import (
        article_source_for_catalog,
    )

    catalog = session.get(GrammarCatalog, grammar_catalog_id)
    if catalog is None:
        raise ValueError("Grammar article not found")
    source = article_source_for_catalog(session, catalog)
    if not catalog_has_article(source):
        raise ValueError("Grammar article not found")
    return catalog


def _learning_language_for_catalog(catalog: GrammarCatalog) -> str:
    return str(catalog.learning_language_code or "").strip().lower()


def _append_read_event(
    session: Session,
    *,
    user_id: int,
    grammar_catalog_id: int,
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
            grammar_catalog_id=grammar_catalog_id,
            learning_language=learning_language,
            started_at=started_at,
            ended_at=ended_at,
            duration_seconds=duration_seconds,
            created_at=ended_at,
        )
    )


def _flush_open_session(
    session: Session,
    *,
    row: UserGrammar,
    catalog: GrammarCatalog,
    ended_at: datetime,
    credit_read_seconds: bool,
) -> int:
    """Close an open segment: always write an event; credit total_read_seconds only when asked."""
    started_at = row.session_started_at
    if started_at is None:
        return 0
    delta = _capped_delta_seconds(
        started_at,
        ended_at,
        GRAMMAR_READ_SEGMENT_CAP_SECONDS,
    )
    if credit_read_seconds:
        row.total_read_seconds += delta
    _append_read_event(
        session,
        user_id=int(row.user_id),
        grammar_catalog_id=int(row.grammar_catalog_id),
        learning_language=_learning_language_for_catalog(catalog),
        started_at=started_at,
        ended_at=ended_at,
        duration_seconds=delta,
    )
    row.session_started_at = None
    return delta


def reading_start(
    session: Session,
    *,
    user_id: int,
    grammar_catalog_id: int,
    credit_read_seconds: bool = True,
) -> Tuple[UserGrammar, bool]:
    """
    Begin or continue a reading segment. Flushes a stale session_started_at if present.
    Returns (row, created).
    """
    catalog = _require_catalog_article(session, grammar_catalog_id)

    row = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_catalog_id == grammar_catalog_id,
        )
    ).first()
    now = _utc_now()
    created = False
    if row is None:
        row = UserGrammar(
            user_id=user_id,
            grammar_catalog_id=grammar_catalog_id,
            is_favorite=False,
            is_read=False,
            total_read_seconds=0,
            session_started_at=now,
            created_at=now,
            updated_at=now,
        )
        session.add(row)
        created = True
    else:
        if row.session_started_at is not None:
            _flush_open_session(
                session,
                row=row,
                catalog=catalog,
                ended_at=now,
                credit_read_seconds=credit_read_seconds,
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
    grammar_catalog_id: int,
    credit_read_seconds: bool = True,
) -> Optional[UserGrammar]:
    """End the current segment; idempotent. Returns None if no user_grammar row exists."""
    row = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_catalog_id == grammar_catalog_id,
        )
    ).first()
    now = _utc_now()
    if row is None:
        return None

    if row.session_started_at is None:
        return row

    catalog = _require_catalog_article(session, grammar_catalog_id)
    _flush_open_session(
        session,
        row=row,
        catalog=catalog,
        ended_at=now,
        credit_read_seconds=credit_read_seconds,
    )
    row.updated_at = now
    session.add(row)
    session.commit()
    session.refresh(row)
    return row


def set_article_read(
    session: Session,
    *,
    user_id: int,
    grammar_catalog_id: int,
    is_read: bool,
) -> Optional[UserGrammar]:
    """Mark the article lesson finished or unfinished. Does not use read time."""
    catalog = _require_catalog_article(session, grammar_catalog_id)

    row = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_catalog_id == grammar_catalog_id,
        )
    ).first()
    now = _utc_now()
    was_read = row is not None and bool(row.is_read)

    if not is_read:
        if row is None:
            return None
        if row.session_started_at is not None:
            _flush_open_session(
                session,
                row=row,
                catalog=catalog,
                ended_at=now,
                credit_read_seconds=True,
            )
        row.is_read = False
        row.updated_at = now
        session.add(row)
        session.commit()
        session.refresh(row)
        return row

    if not was_read:
        from app.services.cefr_progress_service.xp_store import ensure_xp_initialized

        ensure_xp_initialized(
            session,
            user_id=user_id,
            language_code=str(catalog.learning_language_code or ""),
        )

    if row is None:
        row = UserGrammar(
            user_id=user_id,
            grammar_catalog_id=grammar_catalog_id,
            is_favorite=False,
            is_read=True,
            total_read_seconds=0,
            session_started_at=None,
            created_at=now,
            updated_at=now,
        )
        session.add(row)
    else:
        if row.session_started_at is not None:
            _flush_open_session(
                session,
                row=row,
                catalog=catalog,
                ended_at=now,
                credit_read_seconds=True,
            )
        row.is_read = True
        row.updated_at = now
        session.add(row)
    if not was_read:
        from app.services.cefr_progress_service.awards import award_theory_lesson_xp

        award_theory_lesson_xp(
            session,
            user_id=user_id,
            language_code=str(catalog.learning_language_code or ""),
        )
    session.commit()
    session.refresh(row)
    return row


def set_favorite(
    session: Session,
    *,
    user_id: int,
    grammar_catalog_id: int,
    is_favorite: bool,
) -> UserGrammar:
    _require_catalog_article(session, grammar_catalog_id)

    row = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_catalog_id == grammar_catalog_id,
        )
    ).first()
    now = _utc_now()
    if row is None:
        row = UserGrammar(
            user_id=user_id,
            grammar_catalog_id=grammar_catalog_id,
            is_favorite=is_favorite,
            is_read=False,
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


def user_grammar_map_for_catalogs(
    session: Session,
    *,
    user_id: int,
    grammar_catalog_ids: list[int],
) -> dict[int, UserGrammar]:
    if not grammar_catalog_ids:
        return {}
    rows = session.exec(
        select(UserGrammar).where(
            UserGrammar.user_id == user_id,
            UserGrammar.grammar_catalog_id.in_(grammar_catalog_ids),
        )
    ).all()
    return {int(r.grammar_catalog_id): r for r in rows}


def record_question_answer(
    session: Session,
    *,
    user_id: int,
    grammar_question_id: int,
    succeeded: bool,
) -> UserGrammarQuestion:
    """Append one attempt event. Raises ValueError if the question is missing."""
    question = session.get(GrammarQuestion, grammar_question_id)
    if question is None:
        raise ValueError("Grammar question not found")
    catalog = session.get(GrammarCatalog, question.grammar_catalog_id)
    already_read = False
    if catalog is not None:
        grammar_row = session.exec(
            select(UserGrammar).where(
                UserGrammar.user_id == user_id,
                UserGrammar.grammar_catalog_id == catalog.id,
            )
        ).first()
        already_read = grammar_row is not None and bool(grammar_row.is_read)
    from app.services.cefr_progress_service.xp_store import ensure_xp_initialized

    if catalog is not None:
        ensure_xp_initialized(
            session,
            user_id=user_id,
            language_code=str(catalog.learning_language_code or ""),
        )
    previous = session.exec(
        select(UserGrammarQuestion)
        .where(UserGrammarQuestion.user_id == user_id)
        .where(UserGrammarQuestion.grammar_question_id == grammar_question_id)
        .order_by(UserGrammarQuestion.id.desc())
    ).first()
    event = UserGrammarQuestion(
        user_id=user_id,
        grammar_question_id=grammar_question_id,
        succeeded=bool(succeeded),
        liked=bool(previous.liked) if previous is not None else False,
        disliked=bool(previous.disliked) if previous is not None else False,
        answered_at=_utc_now(),
    )
    session.add(event)
    if succeeded and already_read and catalog is not None:
        from app.services.cefr_progress_service.awards import award_theory_exercise_xp

        award_theory_exercise_xp(
            session,
            user_id=user_id,
            language_code=str(catalog.learning_language_code or ""),
        )
    session.commit()
    session.refresh(event)
    return event


def latest_question_feedback(
    session: Session,
    *,
    user_id: int,
    question_ids: list[int],
) -> dict[int, tuple[bool, bool]]:
    """Latest liked/disliked per question for this user (id desc)."""
    ids = [int(qid) for qid in question_ids if int(qid) > 0]
    if not ids:
        return {}
    rows = session.exec(
        select(UserGrammarQuestion)
        .where(UserGrammarQuestion.user_id == user_id)
        .where(UserGrammarQuestion.grammar_question_id.in_(ids))
        .order_by(UserGrammarQuestion.id.desc())
    ).all()
    out: dict[int, tuple[bool, bool]] = {}
    for row in rows:
        qid = int(row.grammar_question_id)
        if qid in out:
            continue
        out[qid] = (bool(row.liked), bool(row.disliked))
    return out


def set_question_feedback(
    session: Session,
    *,
    user_id: int,
    grammar_question_id: int,
    liked: bool,
    disliked: bool,
) -> UserGrammarQuestion:
    """Store thumbs on the latest attempt row (or insert one if missing).

    Liked and disliked are mutually exclusive.
    """
    question = session.get(GrammarQuestion, grammar_question_id)
    if question is None:
        raise ValueError("Grammar question not found")
    liked_flag = bool(liked)
    disliked_flag = bool(disliked)
    if liked_flag:
        disliked_flag = False
    elif disliked_flag:
        liked_flag = False
    event = session.exec(
        select(UserGrammarQuestion)
        .where(UserGrammarQuestion.user_id == user_id)
        .where(UserGrammarQuestion.grammar_question_id == grammar_question_id)
        .order_by(UserGrammarQuestion.id.desc())
    ).first()
    if event is None:
        event = UserGrammarQuestion(
            user_id=user_id,
            grammar_question_id=grammar_question_id,
            succeeded=True,
            liked=liked_flag,
            disliked=disliked_flag,
            answered_at=_utc_now(),
        )
        session.add(event)
    else:
        event.liked = liked_flag
        event.disliked = disliked_flag
        session.add(event)
    session.commit()
    session.refresh(event)
    return event


def reconcile_grammar_read_events(session: Session) -> int:
    """Insert catch-up events where total_read_seconds exceeds recorded event time.

    One event per lagging user_grammar row, dated at updated_at. Does not commit.
    Returns the number of events inserted.
    """
    summed_rows = session.exec(
        select(
            UserGrammarReadEvent.user_id,
            UserGrammarReadEvent.grammar_catalog_id,
            func.coalesce(func.sum(UserGrammarReadEvent.duration_seconds), 0),
        ).group_by(
            UserGrammarReadEvent.user_id,
            UserGrammarReadEvent.grammar_catalog_id,
        )
    ).all()
    summed: dict[tuple[int, int], int] = {
        (int(user_id), int(catalog_id)): int(total or 0)
        for user_id, catalog_id, total in summed_rows
    }

    inserted = 0
    for row in session.exec(select(UserGrammar)).all():
        gap = int(row.total_read_seconds or 0) - summed.get(
            (int(row.user_id), int(row.grammar_catalog_id)),
            0,
        )
        if gap <= 0:
            continue
        catalog = session.get(GrammarCatalog, row.grammar_catalog_id)
        if catalog is None:
            continue
        ended_at = row.updated_at or _utc_now()
        _append_read_event(
            session,
            user_id=int(row.user_id),
            grammar_catalog_id=int(row.grammar_catalog_id),
            learning_language=_learning_language_for_catalog(catalog),
            started_at=ended_at - timedelta(seconds=gap),
            ended_at=ended_at,
            duration_seconds=gap,
        )
        inserted += 1
    return inserted


# Older name used by call sites during the article-table era.
user_grammar_map_for_articles = user_grammar_map_for_catalogs
