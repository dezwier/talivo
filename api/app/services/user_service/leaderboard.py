"""
Leaderboard aggregations.

Two public "running period" helpers (`get_*_leaderboard_data`) and two
"by language for closed period" helpers (`*_by_language`) used by the
trophy awarding flow. Both cover unique-word counts — learning words
(practiced cards still in learning bins) and graduated words
(`graduated_at` in the window) — at different aggregation grains.
"""
from __future__ import annotations

from collections import defaultdict
from datetime import datetime, timezone
from typing import Iterable, List, Optional, Tuple

from sqlalchemy.orm import aliased
from sqlmodel import Session, select

from app.models.models import Exercise, Lemma, User
from app.models.user_lemma_script import UserLemmaScript
from app.services.lemma_script_service import build_default_script_text_subquery
from app.services.platform_config import get_leitner_graduation_bin
from app.utils.text_utils import iter_word_tokens


def _aggregate_unique_word_counts(
    rows: Iterable,
    *,
    by_language: bool,
) -> List[Tuple]:
    """Count distinct tokens from ``(user_id, language_code, term)`` rows."""
    if by_language:
        buckets: dict[tuple[int, str], set[str]] = defaultdict(set)
        for row in rows:
            buckets[(int(row.user_id), str(row.language_code))].update(
                iter_word_tokens(row.term)
            )
        return [
            (uid, lang, len(words))
            for (uid, lang), words in buckets.items()
            if words
        ]
    buckets_user: dict[int, set[str]] = defaultdict(set)
    for row in rows:
        buckets_user[int(row.user_id)].update(iter_word_tokens(row.term))
    return [(uid, len(words)) for uid, words in buckets_user.items() if words]


def _learning_word_term_rows(
    session: Session,
    time_frame_start: Optional[datetime],
    time_frame_end: Optional[datetime],
    language_filter: Optional[List[str]],
):
    """Default texts of cards practiced in the window, still in learning bins."""
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)
    graduation_bin = get_leitner_graduation_bin()
    default_text_subquery = build_default_script_text_subquery(language_filter)

    query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            default_text_subquery.c.default_text.label("term"),
        )
        .select_from(Exercise)
        .join(
            user_lemma_alias,
            Exercise.user_lemma_script_id == user_lemma_alias.id,  # type: ignore[attr-defined]
        )
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .join(
            default_text_subquery,
            default_text_subquery.c.lemma_id == lemma_alias.id,
        )
        .join(User, user_lemma_alias.user_id == User.id)
        .where(
            user_lemma_alias.leitner_bin >= 1,
            user_lemma_alias.leitner_bin < graduation_bin,
        )
    )
    if language_filter:
        query = query.where(lemma_alias.language_code.in_(language_filter))  # type: ignore[attr-defined]
    if time_frame_start is not None:
        query = query.where(Exercise.start_time >= time_frame_start)  # type: ignore[attr-defined]
    if time_frame_end is not None:
        query = query.where(Exercise.start_time < time_frame_end)  # type: ignore[attr-defined]
    return session.exec(query).all()


def _graduated_word_term_rows(
    session: Session,
    period_start: datetime,
    period_end: datetime,
    language_filter: Optional[List[str]],
):
    """Default texts of cards whose ``graduated_at`` is in ``[period_start, period_end)``."""
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)
    default_text_subquery = build_default_script_text_subquery(language_filter)

    query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            default_text_subquery.c.default_text.label("term"),
        )
        .select_from(user_lemma_alias)
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .join(
            default_text_subquery,
            default_text_subquery.c.lemma_id == lemma_alias.id,
        )
        .join(User, user_lemma_alias.user_id == User.id)
        .where(
            user_lemma_alias.graduated_at.isnot(None),
            user_lemma_alias.graduated_at >= period_start,
            user_lemma_alias.graduated_at < period_end,
        )
    )
    if language_filter:
        query = query.where(lemma_alias.language_code.in_(language_filter))  # type: ignore[attr-defined]
    return session.exec(query).all()


def get_learning_words_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """Unique words among learning-bin cards practiced in ``[start, end)``."""
    rows = _learning_word_term_rows(
        session, time_frame_start, time_frame_end, language_filter
    )
    return _aggregate_unique_word_counts(rows, by_language=False)


def get_graduated_words_in_period_leaderboard_data(
    session: Session,
    period_start: datetime,
    period_end: datetime,
    language_filter: Optional[List[str]],
) -> List[Tuple[int, int]]:
    """Unique words among cards with ``graduated_at`` in ``[period_start, period_end)``."""
    rows = _graduated_word_term_rows(
        session, period_start, period_end, language_filter
    )
    return _aggregate_unique_word_counts(rows, by_language=False)


def get_graduated_words_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """Running graduated-words count: ``[time_frame_start, time_frame_end or now)``."""
    if time_frame_start is None:
        return []
    end = time_frame_end if time_frame_end is not None else datetime.now(timezone.utc)
    return get_graduated_words_in_period_leaderboard_data(
        session, time_frame_start, end, language_filter
    )


def get_learning_words_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Unique learning words per (user, language) for a closed period."""
    rows = _learning_word_term_rows(session, period_start, period_end, None)
    return _aggregate_unique_word_counts(rows, by_language=True)


def get_graduated_words_in_period_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Unique graduated words per (user, language) for a closed period."""
    rows = _graduated_word_term_rows(session, period_start, period_end, None)
    return _aggregate_unique_word_counts(rows, by_language=True)
