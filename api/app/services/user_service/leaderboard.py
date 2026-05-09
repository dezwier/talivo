"""
Leaderboard aggregations.

Three public "running period" helpers (`get_*_leaderboard_data`) and three
"by language for closed period" helpers (`_get_*_by_language`) used by the
trophy awarding flow. The two halves cover the same three categories — cards
made, cards learned, cards graduated — at different aggregation grains.
"""
from __future__ import annotations

from datetime import datetime, timezone
from typing import List, Optional, Tuple

from sqlalchemy.orm import aliased
from sqlmodel import Session, func, select

from app.models.models import Concept, Exercise, Lemma, User
from app.models.user_lemma_script import UserLemmaScript


def get_cards_made_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """Concepts created per user. Optional language filter joins via Lemma."""
    if language_filter:
        lemma_alias = aliased(Lemma)
        query = (
            select(
                Concept.user_id,
                func.count(func.distinct(Concept.id)).label("count"),
            )
            .join(lemma_alias, Concept.id == lemma_alias.concept_id)  # type: ignore[attr-defined]
            .join(User, Concept.user_id == User.id)
            .where(
                Concept.user_id.isnot(None),  # type: ignore[attr-defined]
                lemma_alias.language_code.in_(language_filter),  # type: ignore[attr-defined]
            )
            .group_by(Concept.user_id)
        )
    else:
        query = (
            select(
                Concept.user_id,
                func.count(Concept.id).label("count"),
            )
            .join(User, Concept.user_id == User.id)
            .where(
                Concept.user_id.isnot(None),  # type: ignore[attr-defined]
            )
            .group_by(Concept.user_id)
        )

    if time_frame_start is not None:
        query = query.where(Concept.created_at >= time_frame_start)  # type: ignore[attr-defined]
    if time_frame_end is not None:
        query = query.where(Concept.created_at < time_frame_end)  # type: ignore[attr-defined]

    results = session.exec(query).all()
    return [(row.user_id, row.count) for row in results]


def get_cards_learned_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """Distinct cards practiced per user in [start, end). All languages summed.

    Counts ``user_lemma_script_id`` (cards), not exercises. Excludes graduated
    cards (Leitner bin >= 10).
    """
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)

    query = (
        select(
            user_lemma_alias.user_id,
            func.count(func.distinct(Exercise.user_lemma_script_id)).label("count"),
        )
        .select_from(Exercise)
        .join(user_lemma_alias, Exercise.user_lemma_script_id == user_lemma_alias.id)  # type: ignore[attr-defined]
        .join(User, user_lemma_alias.user_id == User.id)
    )

    if language_filter:
        query = query.join(
            lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id  # type: ignore[attr-defined]
        ).where(lemma_alias.language_code.in_(language_filter))  # type: ignore[attr-defined]

    query = query.where(
        user_lemma_alias.leitner_bin >= 1,
        user_lemma_alias.leitner_bin < 10,
    )

    if time_frame_start is not None:
        query = query.where(Exercise.start_time >= time_frame_start)  # type: ignore[attr-defined]
    if time_frame_end is not None:
        query = query.where(Exercise.start_time < time_frame_end)  # type: ignore[attr-defined]

    query = query.group_by(user_lemma_alias.user_id)  # type: ignore[attr-defined]
    results = session.exec(query).all()
    return [(row.user_id, row.count) for row in results]


def get_graduated_in_period_leaderboard_data(
    session: Session,
    period_start: datetime,
    period_end: datetime,
    language_filter: Optional[List[str]],
) -> List[Tuple[int, int]]:
    """Cards whose ``graduated_at`` is in ``[period_start, period_end)``."""
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)

    query = (
        select(
            user_lemma_alias.user_id,
            func.count(func.distinct(user_lemma_alias.id)).label("count"),
        )
        .select_from(user_lemma_alias)
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .join(User, user_lemma_alias.user_id == User.id)
        .where(
            user_lemma_alias.graduated_at.isnot(None),
            user_lemma_alias.graduated_at >= period_start,
            user_lemma_alias.graduated_at < period_end,
        )
    )

    if language_filter:
        query = query.where(lemma_alias.language_code.in_(language_filter))  # type: ignore[attr-defined]

    query = query.group_by(user_lemma_alias.user_id)  # type: ignore[attr-defined]
    results = session.exec(query).all()
    return [(row.user_id, row.count) for row in results]


def get_graduated_leaderboard_data(
    session: Session,
    time_frame_start: Optional[datetime],
    language_filter: Optional[List[str]],
    time_frame_end: Optional[datetime] = None,
) -> List[Tuple[int, int]]:
    """Running graduate count: ``[time_frame_start, time_frame_end or now)``."""
    if time_frame_start is None:
        return []
    end = time_frame_end if time_frame_end is not None else datetime.now(timezone.utc)
    return get_graduated_in_period_leaderboard_data(
        session, time_frame_start, end, language_filter
    )


def get_cards_made_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Concepts created per (user, language) for a closed period."""
    lemma_alias = aliased(Lemma)
    query = (
        select(
            Concept.user_id,
            lemma_alias.language_code,
            func.count(func.distinct(Concept.id)).label("count"),
        )
        .join(lemma_alias, Concept.id == lemma_alias.concept_id)  # type: ignore[attr-defined]
        .where(
            Concept.user_id.isnot(None),  # type: ignore[attr-defined]
            Concept.created_at >= period_start,  # type: ignore[attr-defined]
            Concept.created_at < period_end,  # type: ignore[attr-defined]
        )
        .group_by(Concept.user_id, lemma_alias.language_code)
    )
    results = session.exec(query).all()
    return [(int(row[0]), str(row[1]), int(row[2])) for row in results]


def get_cards_learned_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Distinct cards practiced per (user, language) for a closed period."""
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)
    query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            func.count(func.distinct(Exercise.user_lemma_script_id)).label("count"),
        )
        .select_from(Exercise)
        .join(user_lemma_alias, Exercise.user_lemma_script_id == user_lemma_alias.id)  # type: ignore[attr-defined]
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .where(
            user_lemma_alias.leitner_bin >= 1,
            user_lemma_alias.leitner_bin < 10,
            Exercise.start_time >= period_start,  # type: ignore[attr-defined]
            Exercise.start_time < period_end,  # type: ignore[attr-defined]
        )
        .group_by(user_lemma_alias.user_id, lemma_alias.language_code)  # type: ignore[attr-defined]
    )
    results = session.exec(query).all()
    return [(int(row[0]), str(row[1]), int(row[2])) for row in results]


def get_graduated_in_period_leaderboard_data_by_language(
    session: Session,
    period_start: datetime,
    period_end: datetime,
) -> List[Tuple[int, str, int]]:
    """Graduate counts per (user, language) for a closed period."""
    user_lemma_alias = aliased(UserLemmaScript)
    lemma_alias = aliased(Lemma)
    query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label("count"),
        )
        .join(lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)  # type: ignore[attr-defined]
        .where(
            user_lemma_alias.graduated_at.isnot(None),
            user_lemma_alias.graduated_at >= period_start,
            user_lemma_alias.graduated_at < period_end,
        )
        .group_by(user_lemma_alias.user_id, lemma_alias.language_code)  # type: ignore[attr-defined]
    )
    results = session.exec(query).all()
    return [(int(row[0]), str(row[1]), int(row[2])) for row in results]


# Underscore aliases preserved during the transition (the old module exposed
# these as private). New callers should import the public names above.
_get_cards_made_leaderboard_data_by_language = get_cards_made_leaderboard_data_by_language
_get_cards_learned_leaderboard_data_by_language = get_cards_learned_leaderboard_data_by_language
_get_graduated_in_period_leaderboard_data_by_language = (
    get_graduated_in_period_leaderboard_data_by_language
)
