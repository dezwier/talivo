"""
User listing + per-user stats aggregation used by admin/community surfaces.
"""
from __future__ import annotations

import re
from collections import defaultdict
from typing import List, Optional, Tuple

from sqlalchemy.orm import aliased
from sqlmodel import Session, func, select

from app.models.models import Lemma, User
from app.models.user_lemma_script import UserLemmaScript
from app.schemas.leaderboard import UserLanguageStat, UserWithStatsResponse
from app.services.lemma_script_service import build_default_script_text_subquery
from app.services.object_storage import public_asset_url
from app.services.subscription_service import get_subscriber_user_ids


def get_all_users(session: Session) -> List[User]:
    """All users, no ordering guarantee."""
    return session.exec(select(User)).all()


def get_all_users_sorted_by_username(session: Session) -> List[User]:
    """All users, ordered by ``username``."""
    return session.exec(select(User).order_by(User.username)).all()  # type: ignore[attr-defined]


def count_users(session: Session) -> int:
    """Total user rows."""
    return int(session.exec(select(func.count()).select_from(User)).one() or 0)


def list_users_sorted_by_username(
    session: Session,
    *,
    offset: int,
    limit: int,
) -> List[User]:
    """Paginated users ordered by ``username``."""
    return list(
        session.exec(
            select(User)
            .order_by(User.username)  # type: ignore[attr-defined]
            .offset(offset)
            .limit(limit)
        ).all()
    )


def get_users_by_ids(session: Session, user_ids: List[int]) -> List[User]:
    """Users matching any of ``user_ids``. Empty list shortcut."""
    if not user_ids:
        return []
    return session.exec(select(User).where(User.id.in_(user_ids))).all()  # type: ignore[attr-defined]


def get_user_stats_data(session: Session) -> Tuple[List, List]:
    """Aggregated lemma counts and lemma terms per (user, language).

    Returns ``(stats_results, words_results)`` where stats are
    ``(user_id, language_code, lemma_count)`` rows and words are
    ``(user_id, language_code, term)`` rows. Two separate queries because the
    second is a row-per-term enumeration used to compute distinct word counts.
    """
    lemma_alias = aliased(Lemma)
    user_lemma_alias = aliased(UserLemmaScript)
    default_text_subquery = build_default_script_text_subquery()

    stats_query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            func.count(func.distinct(user_lemma_alias.id)).label("lemma_count"),
        )
        .select_from(lemma_alias)
        .join(user_lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
        .group_by(user_lemma_alias.user_id, lemma_alias.language_code)
    )

    stats_results = session.exec(stats_query).all()

    words_query = (
        select(
            user_lemma_alias.user_id,
            lemma_alias.language_code,
            default_text_subquery.c.default_text.label("term"),
        )
        .select_from(lemma_alias)
        .join(user_lemma_alias, user_lemma_alias.lemma_id == lemma_alias.id)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == lemma_alias.id)
    )

    words_results = session.exec(words_query).all()

    return list(stats_results), list(words_results)


def process_user_stats(
    session: Session,
    users: List[User],
    stats_results: List,
    words_results: List,
) -> List[UserWithStatsResponse]:
    """Combine stats + words into ``UserWithStatsResponse`` per user, sorted by total words."""
    from app.schemas.auth import UserResponse

    subscriber_ids = get_subscriber_user_ids(session, [u.id for u in users])

    # Words: split each term and accumulate distinct lowercased words per (user, language).
    words_by_user_language: dict[tuple[int, str], set] = defaultdict(set)
    for row in words_results:
        user_id = row.user_id
        lang_code = row.language_code
        term = row.term
        for word in re.split(r"[\s']+", term):
            word_trimmed = word.strip().lower()
            if word_trimmed:
                words_by_user_language[(user_id, lang_code)].add(word_trimmed)

    stats_by_user: dict[int, list] = defaultdict(list)
    for row in stats_results:
        stats_by_user[row.user_id].append(row)

    users_with_stats: List[UserWithStatsResponse] = []

    for user in users:
        stats_results_for_user = stats_by_user.get(user.id, [])

        language_stats: List[UserLanguageStat] = []
        total_words = 0
        top_language: Optional[str] = None
        top_language_words = 0
        top_language_lemmas = 0

        for row in stats_results_for_user:
            lang_code = row.language_code
            lemma_count = row.lemma_count or 0
            words_count = len(
                words_by_user_language.get((user.id, lang_code), set())
            )
            total_words += words_count

            language_stats.append(
                UserLanguageStat(
                    language_code=lang_code,
                    lemma_count=lemma_count,
                    unique_words_count=words_count,
                )
            )

            if words_count > top_language_words:
                top_language = lang_code
                top_language_words = words_count
                top_language_lemmas = lemma_count

        user_response = UserResponse(
            id=user.id,
            username=user.username,
            email=user.email,
            lang_native=user.lang_native,
            lang_learning=user.lang_learning,
            created_at=user.created_at.isoformat(),
            full_name=user.full_name,
            image_url=public_asset_url(user.image_url),
            leitner_interval_start=user.leitner_interval_start,
            daily_goal=user.daily_goal,
            is_subscriber=user.id in subscriber_ids,
            is_admin=user.is_admin,
            timezone=user.timezone,
        )

        users_with_stats.append(
            UserWithStatsResponse(
                user=user_response,
                top_language=top_language,
                top_language_lemma_count=top_language_lemmas,
                top_language_words_count=top_language_words,
                total_words_learned=total_words,
                language_stats=language_stats,
            )
        )

    users_with_stats.sort(key=lambda x: x.total_words_learned, reverse=True)
    return users_with_stats
