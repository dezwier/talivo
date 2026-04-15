"""Admin analytics aggregations (concepts over time, lemmas by language)."""
from collections import defaultdict
from datetime import date, datetime, timedelta, timezone as dt_timezone
from typing import List, Optional, Tuple
from zoneinfo import ZoneInfo

from sqlalchemy import Integer, and_, case, desc, func, or_
from sqlalchemy.exc import SQLAlchemyError
from sqlmodel import Session, select

from app.models.exercise import Exercise
from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.language import Language
from app.models.lesson import Lesson
from app.models.models import Concept, Lemma
from app.models.user import User
from app.models.user_grammar import UserGrammar
from app.models.user_lemma_script import UserLemmaScript
from app.services.lemma_script_service import build_default_script_text_subquery


def _parse_range(
    from_s: str | None,
    to_s: str | None,
) -> Tuple[datetime, datetime]:
    """Return [start, end) naive UTC datetimes for filtering created_at."""
    try:
        if to_s:
            to_d = date.fromisoformat(to_s.strip()[:10])
        else:
            to_d = date.today()
        if from_s:
            from_d = date.fromisoformat(from_s.strip()[:10])
        else:
            from_d = to_d - timedelta(days=89)
    except ValueError as exc:
        raise ValueError("from and to must be YYYY-MM-DD") from exc
    if from_d > to_d:
        raise ValueError("from must be on or before to")
    start = datetime(from_d.year, from_d.month, from_d.day)
    end = datetime(to_d.year, to_d.month, to_d.day) + timedelta(days=1)
    return start, end


def get_concepts_over_time(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
    entry_kinds: List[str] | None = None,
    scope: str = "card",
) -> List[Tuple[str, int]]:
    """
    Daily counts of concepts created in [from, to] (inclusive calendar days).

    Returns list of (date_str YYYY-MM-DD, count).
    """
    start, end = _parse_range(from_s, to_s)
    if scope not in ("card", "lemma"):
        raise ValueError("scope must be card or lemma")
    if scope == "lemma":
        day_bucket = func.date_trunc("day", Lemma.created_at).label("day")
    else:
        day_bucket = func.date_trunc("day", Concept.created_at).label("day")
    kinds = [str(k).strip().lower() for k in (entry_kinds or []) if str(k).strip()]
    if scope == "lemma":
        stmt = select(day_bucket, func.count(Lemma.id)).where(Lemma.created_at >= start, Lemma.created_at < end)
        if kinds:
            stmt = stmt.where(Lemma.entry_kind.in_(kinds))
    else:
        count_expr = func.count(func.distinct(Concept.id)) if kinds else func.count(Concept.id)
        stmt = select(day_bucket, count_expr).where(Concept.created_at >= start, Concept.created_at < end)
        if kinds:
            stmt = stmt.join(Lemma, Lemma.concept_id == Concept.id).where(Lemma.entry_kind.in_(kinds))
    stmt = stmt.group_by(day_bucket).order_by(day_bucket)
    rows = session.exec(stmt).all()
    out: List[Tuple[str, int]] = []
    for day_val, cnt in rows:
        if day_val is None:
            continue
        if isinstance(day_val, datetime):
            date_str = day_val.strftime("%Y-%m-%d")
        else:
            date_str = str(day_val)[:10]
        out.append((date_str, int(cnt)))
    return out


def get_entry_kind_distribution(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
    entry_kinds: List[str] | None = None,
    scope: str = "card",
) -> List[Tuple[str, int]]:
    """
    Distribution of concept counts by lemma entry kind in [from, to] (inclusive days).

    Returns list of (entry_kind, count).
    """
    start, end = _parse_range(from_s, to_s)
    if scope not in ("card", "lemma"):
        raise ValueError("scope must be card or lemma")
    kinds = [str(k).strip().lower() for k in (entry_kinds or []) if str(k).strip()]
    if scope == "lemma":
        stmt = (
            select(Lemma.entry_kind, func.count(Lemma.id).label("cnt"))
            .select_from(Lemma)
            .where(Lemma.created_at >= start, Lemma.created_at < end)
        )
    else:
        stmt = (
            select(Lemma.entry_kind, func.count(func.distinct(Concept.id)).label("cnt"))
            .select_from(Concept)
            .join(Lemma, Lemma.concept_id == Concept.id)
            .where(Concept.created_at >= start, Concept.created_at < end)
        )
    if kinds:
        stmt = stmt.where(Lemma.entry_kind.in_(kinds))
    stmt = stmt.group_by(Lemma.entry_kind).order_by(Lemma.entry_kind)

    rows = session.exec(stmt).all()
    out: List[Tuple[str, int]] = []
    for kind, cnt in rows:
        if kind is None:
            continue
        out.append((str(kind), int(cnt or 0)))
    return out


def get_exercises_over_time(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
    exercise_types: List[str] | None = None,
    languages: List[str] | None = None,
) -> List[Tuple[str, int]]:
    """
    Daily counts of exercises completed (by end_time) in [from, to] (inclusive calendar days).

    Optional filters match exercises-by-hour: non-empty exercise_types / languages restrict rows.

    Returns list of (date_str YYYY-MM-DD, count).
    """
    start, end = _parse_range(from_s, to_s)
    day_bucket = func.date_trunc("day", Exercise.end_time).label("day")
    stmt = (
        select(day_bucket, func.count(Exercise.id))
        .select_from(Exercise)
        .join(Lesson, Exercise.lesson_id == Lesson.id)
        .where(Exercise.end_time >= start, Exercise.end_time < end)
    )
    if exercise_types:
        stmt = stmt.where(Exercise.exercise_type.in_(exercise_types))
    if languages:
        stmt = stmt.where(Lesson.learning_language.in_(languages))
    stmt = stmt.group_by(day_bucket).order_by(day_bucket)
    rows = session.exec(stmt).all()
    out: List[Tuple[str, int]] = []
    for day_val, cnt in rows:
        if day_val is None:
            continue
        if isinstance(day_val, datetime):
            date_str = day_val.strftime("%Y-%m-%d")
        else:
            date_str = str(day_val)[:10]
        out.append((date_str, int(cnt)))
    return out


def get_users_over_time(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
    native_languages: List[str] | None = None,
    learning_languages: List[str] | None = None,
) -> List[Tuple[str, int]]:
    """
    Daily counts of users created in [from, to] (inclusive calendar days).

    Optional filters: non-empty native_languages / learning_languages restrict rows.
    """
    start, end = _parse_range(from_s, to_s)
    day_bucket = func.date_trunc("day", User.created_at).label("day")
    stmt = (
        select(day_bucket, func.count(User.id))
        .where(User.created_at >= start, User.created_at < end)
    )
    if native_languages:
        stmt = stmt.where(User.lang_native.in_(native_languages))
    if learning_languages:
        stmt = stmt.where(User.lang_learning.in_(learning_languages))
    stmt = stmt.group_by(day_bucket).order_by(day_bucket)
    rows = session.exec(stmt).all()
    out: List[Tuple[str, int]] = []
    for day_val, cnt in rows:
        if day_val is None:
            continue
        if isinstance(day_val, datetime):
            date_str = day_val.strftime("%Y-%m-%d")
        else:
            date_str = str(day_val)[:10]
        out.append((date_str, int(cnt)))
    return out


def get_user_filter_dimensions(session: Session) -> Tuple[List[Tuple[str, str]], List[Tuple[str, str]]]:
    """
    Distinct (language_code, display name) for native and learning languages on user rows.
    """
    stmt_native = (
        select(User.lang_native, Language.name)
        .join(Language, User.lang_native == Language.code)
        .distinct()
        .order_by(User.lang_native)
    )
    native_rows = session.exec(stmt_native).all()
    natives = [(str(code), str(name)) for code, name in native_rows]

    stmt_learn = (
        select(User.lang_learning, Language.name)
        .join(Language, User.lang_learning == Language.code)
        .distinct()
        .order_by(User.lang_learning)
    )
    learn_rows = session.exec(stmt_learn).all()
    learning = [(str(code), str(name)) for code, name in learn_rows]

    return natives, learning


def get_lemmas_by_language(session: Session, *, scope: str = "lemma") -> List[Tuple[str, str, int]]:
    """
    Count entries per language and return (code, name, count) ordered by count descending.

    scope=lemma: count lemma rows.
    scope=card: count distinct concepts per language.
    """
    if scope not in ("card", "lemma"):
        raise ValueError("scope must be card or lemma")
    cnt = (
        func.count(func.distinct(Lemma.concept_id)).label("cnt")
        if scope == "card"
        else func.count(Lemma.id).label("cnt")
    )
    stmt = (
        select(Lemma.language_code, Language.name, cnt)
        .join(Language, Lemma.language_code == Language.code)
        .group_by(Lemma.language_code, Language.name)
        .order_by(cnt.desc())
    )
    rows = session.exec(stmt).all()
    return [(str(code), str(name), int(c)) for code, name, c in rows]


def grammar_category_key(feature_name: str) -> str:
    """First segment before '.', matching Flutter grammarCatalogCategoryFromFeatureName."""
    if not feature_name:
        return ""
    return feature_name.split(".", 1)[0]


def _like_prefix_after_category(category: str) -> str:
    """Pattern for names under category (category.foo); escape LIKE wildcards in category."""
    esc = (
        category.replace("\\", "\\\\")
        .replace("%", "\\%")
        .replace("_", "\\_")
    )
    return esc + ".%"


def get_grammar_lemma_dimensions(session: Session) -> Tuple[List[Tuple[str, str, int]], List[str], List[str]]:
    """
    (language_code, name, distinct_tagged_lemma_count) per learning language in grammar_catalog,
    ordered by lemma count descending then code. Plus sorted cefr levels and category keys.
    """
    default_text_subquery = build_default_script_text_subquery()
    tag_on = and_(
        GrammarCatalogLemma.grammar_catalog_id == GrammarCatalog.id,
    )
    lemma_on = and_(
        Lemma.id == GrammarCatalogLemma.lemma_id,
        Lemma.language_code == GrammarCatalog.language_code,
        Lemma.id.in_(select(default_text_subquery.c.lemma_id)),
    )
    lemma_cnt = func.count(func.distinct(Lemma.id)).label("lemma_count")
    stmt_langs = (
        select(GrammarCatalog.language_code, Language.name, lemma_cnt)
        .select_from(GrammarCatalog)
        .join(Language, GrammarCatalog.language_code == Language.code)
        .outerjoin(GrammarCatalogLemma, tag_on)
        .outerjoin(Lemma, lemma_on)
        .group_by(GrammarCatalog.language_code, Language.name)
        .order_by(desc(lemma_cnt), GrammarCatalog.language_code)
    )
    lang_rows = session.exec(stmt_langs).all()
    languages: List[Tuple[str, str, int]] = []
    for row in lang_rows:
        code = row[0]
        name = row[1]
        c_raw = row[2]
        c = str(code)
        languages.append((c, str(name), int(c_raw or 0)))

    stmt_cefr = select(GrammarCatalog.cefr).distinct().order_by(GrammarCatalog.cefr)
    cefr_rows = session.exec(stmt_cefr).all()
    cefr_levels: List[str] = []
    for r in cefr_rows:
        v = _first_scalar_column(r) if not isinstance(r, str) else r
        v = str(v).strip()
        if v and v not in cefr_levels:
            cefr_levels.append(v)

    stmt_names = select(GrammarCatalog.name).distinct()
    name_rows = session.exec(stmt_names).all()
    cat_set: set[str] = set()
    for r in name_rows:
        nm = _first_scalar_column(r) if not isinstance(r, str) else r
        ck = grammar_category_key(str(nm))
        if ck:
            cat_set.add(ck)
    categories = sorted(cat_set, key=str.lower)

    return languages, cefr_levels, categories


def get_grammar_feature_lemma_counts(
    session: Session,
    *,
    languages: List[str] | None = None,
    primary_only: bool = False,
    cefr: str | None = None,
    category: str | None = None,
) -> List[Tuple[int, str, int, str, int | None, str]]:
    """
    Per grammar_catalog row: distinct lemma count (global, no user visibility filter).
    Lemmas must match catalog language_code and have non-empty trimmed term.

    Returns tuples: id, name, lemma_count, cefr, step, category_key.
    """
    langs_f = [str(x).strip().lower() for x in (languages or []) if str(x).strip()]
    cefr_f = str(cefr).strip() if cefr is not None else ""
    cat_f = str(category).strip() if category is not None else ""

    conditions: list = []
    if langs_f:
        conditions.append(GrammarCatalog.language_code.in_(langs_f))
    if cefr_f:
        conditions.append(GrammarCatalog.cefr == cefr_f)
    if cat_f:
        pattern = _like_prefix_after_category(cat_f)
        conditions.append(
            or_(
                GrammarCatalog.name == cat_f,
                GrammarCatalog.name.like(pattern, escape="\\"),
            )
        )

    default_text_subquery = build_default_script_text_subquery()
    tag_on = and_(
        GrammarCatalogLemma.grammar_catalog_id == GrammarCatalog.id,
    )
    if primary_only:
        tag_on = and_(tag_on, GrammarCatalogLemma.is_primary.is_(True))

    lemma_on = and_(
        Lemma.id == GrammarCatalogLemma.lemma_id,
        Lemma.language_code == GrammarCatalog.language_code,
        Lemma.id.in_(select(default_text_subquery.c.lemma_id)),
    )

    cnt = func.count(func.distinct(Lemma.id)).label("lemma_count")
    stmt = (
        select(
            GrammarCatalog.id,
            GrammarCatalog.name,
            GrammarCatalog.cefr,
            GrammarCatalog.step,
            cnt,
        )
        .select_from(GrammarCatalog)
        .outerjoin(GrammarCatalogLemma, tag_on)
        .outerjoin(Lemma, lemma_on)
    )
    if conditions:
        stmt = stmt.where(and_(*conditions))
    stmt = stmt.group_by(
        GrammarCatalog.id,
        GrammarCatalog.name,
        GrammarCatalog.cefr,
        GrammarCatalog.step,
    ).order_by(GrammarCatalog.language_code, GrammarCatalog.name)
    rows = session.exec(stmt).all()
    out: List[Tuple[int, str, int, str, int | None, str]] = []
    for row in rows:
        gid = row[0]
        nm = row[1]
        cefr_v = row[2]
        step_v = row[3]
        c = row[4]
        if gid is None:
            continue
        name_s = str(nm or "")
        out.append(
            (
                int(gid),
                name_s,
                int(c or 0),
                str(cefr_v or "").strip(),
                int(step_v) if step_v is not None else None,
                grammar_category_key(name_s),
            )
        )
    return out


def get_grammar_feature_user_grammar_read_seconds(
    session: Session,
    *,
    languages: List[str] | None = None,
    cefr: str | None = None,
    category: str | None = None,
) -> List[Tuple[int, int, int, int]]:
    """
    Per grammar_catalog row: sum of user_grammar.total_read_seconds for all rows
    linked via grammar_article (all time), count of distinct users with
    total_read_seconds > 0, and count of user_grammar rows with is_favorite
    true (one per user×article locale). Same catalog filters as lemma counts.

    Returns tuples: grammar_catalog_id, total_read_seconds, reader_count, favorite_count.
    """
    langs_f = [str(x).strip().lower() for x in (languages or []) if str(x).strip()]
    cefr_f = str(cefr).strip() if cefr is not None else ""
    cat_f = str(category).strip() if category is not None else ""

    conditions: list = []
    if langs_f:
        conditions.append(GrammarCatalog.language_code.in_(langs_f))
    if cefr_f:
        conditions.append(GrammarCatalog.cefr == cefr_f)
    if cat_f:
        pattern = _like_prefix_after_category(cat_f)
        conditions.append(
            or_(
                GrammarCatalog.name == cat_f,
                GrammarCatalog.name.like(pattern, escape="\\"),
            )
        )

    ug_on = UserGrammar.grammar_article_id == GrammarArticle.id
    total_sec = func.coalesce(func.sum(UserGrammar.total_read_seconds), 0).label(
        "total_read_seconds"
    )
    reader_user = case(
        (UserGrammar.total_read_seconds > 0, UserGrammar.user_id),
        else_=None,
    )
    reader_count = func.count(func.distinct(reader_user)).label("reader_count")
    favorite_count = func.coalesce(
        func.sum(case((UserGrammar.is_favorite.is_(True), 1), else_=0)),
        0,
    ).label("favorite_count")

    stmt = (
        select(
            GrammarCatalog.id,
            total_sec,
            reader_count,
            favorite_count,
        )
        .select_from(GrammarCatalog)
        .outerjoin(
            GrammarArticle,
            GrammarArticle.grammar_catalog_id == GrammarCatalog.id,
        )
        .outerjoin(UserGrammar, ug_on)
    )
    if conditions:
        stmt = stmt.where(and_(*conditions))
    stmt = stmt.group_by(
        GrammarCatalog.id,
        GrammarCatalog.language_code,
        GrammarCatalog.name,
    ).order_by(GrammarCatalog.language_code, GrammarCatalog.name)
    rows = session.exec(stmt).all()
    out: List[Tuple[int, int, int, int]] = []
    for row in rows:
        gid = row[0]
        if gid is None:
            continue
        sec = int(row[1] or 0)
        readers = int(row[2] or 0)
        favs = int(row[3] or 0)
        out.append((int(gid), sec, readers, favs))
    return out


def _first_scalar_column(row: object) -> str:
    """
    Single-column select rows may be returned as plain str or as Row/tuple.
    Using row[0] on a str returns only the first character — never do that.
    """
    if row is None:
        return ""
    if isinstance(row, str):
        return row
    if isinstance(row, (tuple, list)):
        if not row:
            return ""
        return str(row[0])
    return str(row[0])


def _user_zoneinfo(tz_str: str | None) -> ZoneInfo:
    """IANA zone from user profile; invalid or empty → UTC."""
    if not tz_str or not str(tz_str).strip():
        return ZoneInfo("UTC")
    try:
        return ZoneInfo(str(tz_str).strip())
    except Exception:
        return ZoneInfo("UTC")


def get_exercise_filter_dimensions(session: Session) -> Tuple[List[str], List[Tuple[str, str]]]:
    """
    Distinct exercise_type values and (language_code, name) pairs that appear in exercises.
    """
    stmt_types = select(Exercise.exercise_type).distinct().order_by(Exercise.exercise_type)
    type_rows = session.exec(stmt_types).all()
    _type_set: set[str] = set()
    for r in type_rows:
        if r is None:
            continue
        v = _first_scalar_column(r)
        if v:
            _type_set.add(v)
    exercise_types = sorted(_type_set)

    stmt_langs = (
        select(Lesson.learning_language, Language.name)
        .select_from(Exercise)
        .join(Lesson, Exercise.lesson_id == Lesson.id)
        .join(Language, Lesson.learning_language == Language.code)
        .distinct()
        .order_by(Lesson.learning_language)
    )
    lang_rows = session.exec(stmt_langs).all()
    seen_codes: set[str] = set()
    languages: List[Tuple[str, str]] = []
    for code, name in lang_rows:
        c = str(code)
        if c in seen_codes:
            continue
        seen_codes.add(c)
        languages.append((c, str(name)))
    return exercise_types, languages


def _slot_count_for_breakdown(breakdown: str, granularity: str) -> int:
    if breakdown == "time_of_day":
        return 48 if granularity == "half_hour" else 24
    if breakdown == "weekday":
        return 7
    if breakdown == "day_of_month":
        return 31
    if breakdown == "day_of_year":
        return 366
    raise ValueError(f"unknown breakdown: {breakdown}")


def _local_slot_index(local: datetime, breakdown: str, granularity: str) -> int | None:
    """Map local wall time to dense bucket index, or None if out of range."""
    if breakdown == "time_of_day":
        h, minute = local.hour, local.minute
        if granularity == "half_hour":
            slot = h * 2 + (0 if minute < 30 else 1)
        else:
            slot = h
        sc = _slot_count_for_breakdown(breakdown, granularity)
        if slot < 0 or slot >= sc:
            return None
        return slot
    if breakdown == "weekday":
        return int(local.weekday())
    if breakdown == "day_of_month":
        return int(local.day) - 1
    if breakdown == "day_of_year":
        return int(local.timetuple().tm_yday) - 1
    return None


def _aggregate_exercises_python(
    session: Session,
    *,
    start: datetime,
    end: datetime,
    breakdown: str,
    granularity: str,
    exercise_types: List[str] | None,
    languages: List[str] | None,
) -> Tuple[int, List[Tuple[int, int, int, int]]]:
    """
    SQLite (and any engine without PG timezone()): bucket in Python using zoneinfo.
    """
    slot_count = _slot_count_for_breakdown(breakdown, granularity)
    stmt = (
        select(Exercise.end_time, Exercise.result, User.timezone)
        .select_from(Exercise)
        .join(UserLemmaScript, Exercise.user_lemma_script_id == UserLemmaScript.id)
        .join(User, UserLemmaScript.user_id == User.id)
        .join(Lesson, Exercise.lesson_id == Lesson.id)
        .where(Exercise.end_time >= start, Exercise.end_time < end)
    )
    if exercise_types:
        stmt = stmt.where(Exercise.exercise_type.in_(exercise_types))
    if languages:
        stmt = stmt.where(Lesson.learning_language.in_(languages))

    rows = session.exec(stmt).all()
    counts: dict[int, list[int]] = defaultdict(lambda: [0, 0, 0])

    for end_time, result, tz_str in rows:
        if result == "success":
            idx = 0
        elif result == "hint":
            idx = 1
        elif result == "fail":
            idx = 2
        else:
            continue

        if end_time.tzinfo is None:
            dt_utc = end_time.replace(tzinfo=dt_timezone.utc)
        else:
            dt_utc = end_time.astimezone(dt_timezone.utc)

        zone = _user_zoneinfo(tz_str)
        local = dt_utc.astimezone(zone)
        slot = _local_slot_index(local, breakdown, granularity)
        if slot is None or slot < 0 or slot >= slot_count:
            continue
        counts[slot][idx] += 1

    dense: List[Tuple[int, int, int, int]] = []
    for s in range(slot_count):
        sc, hc, fc = counts.get(s, [0, 0, 0])
        dense.append((s, sc, hc, fc))

    return slot_count, dense


def get_exercises_by_local_breakdown(
    session: Session,
    *,
    from_s: str | None,
    to_s: str | None,
    breakdown: str,
    granularity: str,
    exercise_types: List[str] | None,
    languages: List[str] | None,
) -> Tuple[str, Optional[str], int, List[Tuple[int, int, int, int]]]:
    """
    Bucket exercises by end_time in each learner's local wall clock (User.timezone; UTC if null).

    breakdown: time_of_day | weekday | day_of_month | day_of_year
    granularity: only used when breakdown is time_of_day (hour | half_hour).

    Returns (breakdown, granularity or None, slot_count, dense buckets).
    """
    valid = ("time_of_day", "weekday", "day_of_month", "day_of_year")
    if breakdown not in valid:
        raise ValueError(f"breakdown must be one of {valid}")
    if breakdown == "time_of_day":
        if granularity not in ("hour", "half_hour"):
            raise ValueError("granularity must be hour or half_hour when breakdown is time_of_day")
    else:
        granularity = ""

    start, end = _parse_range(from_s, to_s)
    slot_count = _slot_count_for_breakdown(breakdown, granularity or "hour")
    gran_out: Optional[str] = granularity if breakdown == "time_of_day" else None

    dialect_name = session.get_bind().dialect.name
    if dialect_name == "sqlite":
        sc, dense = _aggregate_exercises_python(
            session,
            start=start,
            end=end,
            breakdown=breakdown,
            granularity=granularity or "hour",
            exercise_types=exercise_types,
            languages=languages,
        )
        return breakdown, gran_out, sc, dense

    local_wall = func.timezone(
        func.coalesce(User.timezone, "UTC"),
        func.timezone("UTC", Exercise.end_time),
    )

    if breakdown == "time_of_day":
        if granularity == "half_hour":
            hour_part = func.extract("hour", local_wall)
            minute_part = func.extract("minute", local_wall)
            slot_expr = hour_part * 2 + func.floor(minute_part / 30)
        else:
            slot_expr = func.cast(func.extract("hour", local_wall), Integer)
    elif breakdown == "weekday":
        slot_expr = func.cast(func.extract("isodow", local_wall), Integer) - 1
    elif breakdown == "day_of_month":
        slot_expr = func.cast(func.extract("day", local_wall), Integer) - 1
    else:
        slot_expr = func.cast(func.extract("doy", local_wall), Integer) - 1

    success_sum = func.sum(case((Exercise.result == "success", 1), else_=0)).label("success_count")
    hint_sum = func.sum(case((Exercise.result == "hint", 1), else_=0)).label("hint_count")
    fail_sum = func.sum(case((Exercise.result == "fail", 1), else_=0)).label("fail_count")

    stmt = (
        select(slot_expr.label("slot"), success_sum, hint_sum, fail_sum)
        .select_from(Exercise)
        .join(UserLemmaScript, Exercise.user_lemma_script_id == UserLemmaScript.id)
        .join(User, UserLemmaScript.user_id == User.id)
        .join(Lesson, Exercise.lesson_id == Lesson.id)
        .where(Exercise.end_time >= start, Exercise.end_time < end)
    )
    if exercise_types:
        stmt = stmt.where(Exercise.exercise_type.in_(exercise_types))
    if languages:
        stmt = stmt.where(Lesson.learning_language.in_(languages))
    stmt = stmt.group_by(slot_expr).order_by(slot_expr)

    try:
        rows = session.exec(stmt).all()
    except SQLAlchemyError:
        session.rollback()
        sc, dense = _aggregate_exercises_python(
            session,
            start=start,
            end=end,
            breakdown=breakdown,
            granularity=granularity or "hour",
            exercise_types=exercise_types,
            languages=languages,
        )
        return breakdown, gran_out, sc, dense

    by_slot: dict[int, Tuple[int, int, int]] = {}
    for row in rows:
        slot_val = row[0]
        if slot_val is None:
            continue
        slot_i = int(slot_val)
        if slot_i < 0 or slot_i >= slot_count:
            continue
        by_slot[slot_i] = (int(row[1] or 0), int(row[2] or 0), int(row[3] or 0))

    dense: List[Tuple[int, int, int, int]] = []
    for s in range(slot_count):
        sc, hc, fc = by_slot.get(s, (0, 0, 0))
        dense.append((s, sc, hc, fc))

    return breakdown, gran_out, slot_count, dense
