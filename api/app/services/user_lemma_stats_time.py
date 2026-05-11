"""Time-aggregation helpers for user lemma stats."""

from collections import defaultdict
from datetime import date, datetime
from typing import Dict, List

from sqlalchemy.orm import aliased
from sqlmodel import Session, func, select

from app.models.models import Lesson, UserGrammarReadEvent
from app.schemas.user_lemma_script import PracticeDailyData


def merge_time_by_language_and_date(
    *,
    session: Session,
    user_id: int,
    visible_language_codes: List[str],
    cutoff_date: date,
) -> Dict[str, List[PracticeDailyData]]:
    """Merge lesson time and grammar-read time into per-language daily totals."""
    language_data_map: Dict[str, Dict[str, int]] = defaultdict(dict)
    cutoff_date_str = cutoff_date.isoformat()
    lesson_alias = aliased(Lesson)
    lesson_practice_date = func.date(lesson_alias.end_time)
    bind = session.get_bind()
    dialect_name = bind.dialect.name if bind is not None else ""
    if dialect_name == "sqlite":
        lesson_minutes_expr = (
            func.strftime("%s", lesson_alias.end_time) - func.strftime("%s", lesson_alias.start_time)
        ) / 60.0
    else:
        lesson_minutes_expr = func.extract("epoch", lesson_alias.end_time - lesson_alias.start_time) / 60
    lesson_time_query = (
        select(
            lesson_alias.learning_language.label("language_code"),
            lesson_practice_date.label("practice_date"),
            func.sum(lesson_minutes_expr).label("count"),
        )
        .select_from(lesson_alias)
        .where(
            lesson_alias.user_id == user_id,
            lesson_alias.end_time.isnot(None),
            lesson_alias.start_time.isnot(None),
            lesson_practice_date >= cutoff_date_str,
        )
    )
    if visible_language_codes:
        lesson_time_query = lesson_time_query.where(lesson_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
    lesson_time_query = lesson_time_query.group_by(lesson_alias.learning_language, lesson_practice_date)

    for row in session.exec(lesson_time_query).all():
        lang_code = row.language_code
        practice_date = row.practice_date
        if isinstance(practice_date, date):
            date_str = practice_date.isoformat()
        elif isinstance(practice_date, datetime):
            date_str = practice_date.date().isoformat()
        else:
            date_str = str(practice_date)
        language_data_map[lang_code][date_str] = language_data_map[lang_code].get(date_str, 0) + int(
            row.count or 0
        )

    read_event_alias = aliased(UserGrammarReadEvent)
    event_practice_date = func.date(read_event_alias.ended_at)
    article_time_query = (
        select(
            read_event_alias.learning_language.label("language_code"),
            event_practice_date.label("practice_date"),
            func.sum(read_event_alias.duration_seconds / 60).label("count"),
        )
        .select_from(read_event_alias)
        .where(
            read_event_alias.user_id == user_id,
            event_practice_date >= cutoff_date_str,
        )
    )
    if visible_language_codes:
        article_time_query = article_time_query.where(read_event_alias.learning_language.in_(visible_language_codes))  # type: ignore[attr-defined]
    article_time_query = article_time_query.group_by(
        read_event_alias.learning_language,
        event_practice_date,
    )

    for row in session.exec(article_time_query).all():
        lang_code = row.language_code
        practice_date = row.practice_date
        if isinstance(practice_date, date):
            date_str = practice_date.isoformat()
        elif isinstance(practice_date, datetime):
            date_str = practice_date.date().isoformat()
        else:
            date_str = str(practice_date)
        language_data_map[lang_code][date_str] = language_data_map[lang_code].get(date_str, 0) + int(
            row.count or 0
        )

    return {
        lang_code: [
            PracticeDailyData(date=date_str, count=count)
            for date_str, count in sorted(date_map.items())
        ]
        for lang_code, date_map in sorted(language_data_map.items())
    }
