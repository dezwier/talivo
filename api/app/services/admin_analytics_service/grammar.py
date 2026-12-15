"""Grammar catalog / article analytics aggregations."""
from typing import List, Tuple

from sqlalchemy import and_, case, desc, func, or_
from sqlalchemy.orm import aliased
from sqlmodel import Session, select

from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.grammar_question import GrammarQuestion
from app.models.language import Language
from app.models.models import Lemma
from app.models.user_grammar import UserGrammar
from app.services.admin_analytics_service._shared import first_scalar_column
from app.services.grammar_catalog_service.catalog_version import (
    catalog_is_latest_generation,
)
from app.services.grammar_catalog_service.guide_queue import (
    ComboCoverage,
    attach_versions,
    combo_coverage,
)
from app.services.grammar_catalog_service.pair import (
    ComboBusyness,
    combo_busyness_for_features,
    combo_busyness_sort_key,
    format_grammar_pair_stem,
    normalize_combo_cefr,
    parse_grammar_pair_stem,
    user_counts_by_pair,
)
from app.services.lemma_service.script import build_default_script_text_subquery

_CEFR_ORDER = ("A1", "A2", "B1", "B2", "C1", "C2")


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


def _pair_filter_condition(pair_keys: List[str]):
    """OR of native+learning matches for pair stems like ``en-it``."""
    clauses = []
    for raw in pair_keys:
        try:
            pair = parse_grammar_pair_stem(raw)
        except ValueError:
            continue
        clauses.append(
            and_(
                GrammarCatalog.native_language_code == pair.native,
                GrammarCatalog.learning_language_code == pair.learning,
            )
        )
    if not clauses:
        return None
    if len(clauses) == 1:
        return clauses[0]
    return or_(*clauses)


def get_grammar_lemma_dimensions(session: Session) -> Tuple[List[Tuple[str, str, int]], List[str], List[str]]:
    """(pair_key, display_name, distinct_tagged_lemma_count) per native–learning catalog pair,
    ordered by lemma count descending then pair key. Plus sorted cefr levels and category keys.
    """
    default_text_subquery = build_default_script_text_subquery()
    native_lang = aliased(Language)
    learning_lang = aliased(Language)
    tag_on = and_(
        GrammarCatalogLemma.grammar_catalog_id == GrammarCatalog.id,
    )
    lemma_on = and_(
        Lemma.id == GrammarCatalogLemma.lemma_id,
        Lemma.language_code == GrammarCatalog.learning_language_code,
        Lemma.id.in_(select(default_text_subquery.c.lemma_id)),
    )
    lemma_cnt = func.count(func.distinct(Lemma.id)).label("lemma_count")
    stmt_langs = (
        select(
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            native_lang.name,
            learning_lang.name,
            lemma_cnt,
        )
        .select_from(GrammarCatalog)
        .join(native_lang, GrammarCatalog.native_language_code == native_lang.code)
        .join(learning_lang, GrammarCatalog.learning_language_code == learning_lang.code)
        .outerjoin(GrammarCatalogLemma, tag_on)
        .outerjoin(Lemma, lemma_on)
        .where(catalog_is_latest_generation())
        .group_by(
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            native_lang.name,
            learning_lang.name,
        )
        .order_by(
            desc(lemma_cnt),
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
        )
    )
    lang_rows = session.exec(stmt_langs).all()
    languages: List[Tuple[str, str, int]] = []
    for row in lang_rows:
        native = str(row[0] or "").strip().lower()
        learning = str(row[1] or "").strip().lower()
        native_name = str(row[2] or native)
        learning_name = str(row[3] or learning)
        c_raw = row[4]
        pair_key = f"{native}-{learning}"
        display = f"{native_name} → {learning_name}"
        languages.append((pair_key, display, int(c_raw or 0)))

    stmt_cefr = (
        select(GrammarCatalog.cefr)
        .where(catalog_is_latest_generation())
        .distinct()
        .order_by(GrammarCatalog.cefr)
    )
    cefr_rows = session.exec(stmt_cefr).all()
    cefr_levels: List[str] = []
    for r in cefr_rows:
        v = first_scalar_column(r) if not isinstance(r, str) else r
        v = str(v).strip()
        if v and v not in cefr_levels:
            cefr_levels.append(v)

    stmt_names = (
        select(GrammarCatalog.name).where(catalog_is_latest_generation()).distinct()
    )
    name_rows = session.exec(stmt_names).all()
    cat_set: set[str] = set()
    for r in name_rows:
        nm = first_scalar_column(r) if not isinstance(r, str) else r
        ck = grammar_category_key(str(nm))
        if ck:
            cat_set.add(ck)
    categories = sorted(cat_set, key=str.lower)

    return languages, cefr_levels, categories


def _normalize_filter_values(value: str | List[str] | None) -> List[str]:
    if value is None:
        return []
    if isinstance(value, str):
        trimmed = value.strip()
        return [trimmed] if trimmed else []
    return [str(item).strip() for item in value if str(item).strip()]


def _generation_filter(models: List[str] | None):
    values = [str(item).strip() for item in (models or []) if str(item).strip()]
    if values:
        return GrammarCatalog.model.in_(values)
    return catalog_is_latest_generation()


def _ordered_models(session: Session) -> List[str]:
    newest = func.max(GrammarCatalog.time_inserted)
    stmt = (
        select(GrammarCatalog.model, newest)
        .group_by(GrammarCatalog.model)
        .order_by(newest.desc(), GrammarCatalog.model.asc())
    )
    models: List[str] = []
    for row in session.exec(stmt).all():
        raw = row[0] if not isinstance(row, str) else row
        model = str(raw or "").strip()
        if model and model not in models:
            models.append(model)
    return models


def _catalog_filter_conditions(
    *,
    pair_keys: List[str] | None = None,
    cefr: str | List[str] | None = None,
    category: str | None = None,
    models: List[str] | None = None,
) -> list:
    conditions: list = [_generation_filter(models)]
    keys = [str(x).strip().lower() for x in (pair_keys or []) if str(x).strip()]
    pair_cond = _pair_filter_condition(keys) if keys else None
    if pair_cond is not None:
        conditions.append(pair_cond)
    cefr_values = _normalize_filter_values(cefr)
    cat_f = str(category).strip() if category is not None else ""
    if len(cefr_values) == 1:
        conditions.append(GrammarCatalog.cefr == cefr_values[0])
    elif cefr_values:
        conditions.append(GrammarCatalog.cefr.in_(cefr_values))
    if cat_f:
        pattern = _like_prefix_after_category(cat_f)
        conditions.append(
            or_(
                GrammarCatalog.name == cat_f,
                GrammarCatalog.name.like(pattern, escape="\\"),
            )
        )
    return conditions


def get_grammar_feature_lemma_counts(
    session: Session,
    *,
    languages: List[str] | None = None,
    primary_only: bool = False,
    cefr: str | List[str] | None = None,
    category: str | None = None,
    models: List[str] | None = None,
) -> List[Tuple[int, str, int, str, int | None, str]]:
    """Per grammar_catalog row: distinct lemma count (global, no user visibility filter).

    ``languages`` are pair stems (``en-it``). Lemmas must match catalog learning
    language and have non-empty trimmed term.

    Returns tuples: id, name, lemma_count, cefr, step, category_key.
    """
    conditions = _catalog_filter_conditions(
        pair_keys=languages,
        cefr=cefr,
        category=category,
        models=models,
    )

    default_text_subquery = build_default_script_text_subquery()
    tag_on = and_(
        GrammarCatalogLemma.grammar_catalog_id == GrammarCatalog.id,
    )
    if primary_only:
        tag_on = and_(tag_on, GrammarCatalogLemma.is_primary.is_(True))

    lemma_on = and_(
        Lemma.id == GrammarCatalogLemma.lemma_id,
        Lemma.language_code == GrammarCatalog.learning_language_code,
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
    ).order_by(
        GrammarCatalog.native_language_code,
        GrammarCatalog.learning_language_code,
        GrammarCatalog.name,
    )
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
    cefr: str | List[str] | None = None,
    category: str | None = None,
    models: List[str] | None = None,
) -> List[Tuple[int, int, int, int]]:
    """Per grammar_catalog row: sum of user_grammar.total_read_seconds for all rows
    (all time), count of distinct users with total_read_seconds > 0, and count of
    user_grammar rows with is_favorite true (one per user×catalog). Same catalog
    filters as lemma counts.

    Returns tuples: grammar_catalog_id, total_read_seconds, reader_count, favorite_count.
    """
    conditions = _catalog_filter_conditions(
        pair_keys=languages,
        cefr=cefr,
        category=category,
        models=models,
    )

    ug_on = UserGrammar.grammar_catalog_id == GrammarCatalog.id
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
        .outerjoin(UserGrammar, ug_on)
    )
    if conditions:
        stmt = stmt.where(and_(*conditions))
    stmt = stmt.group_by(
        GrammarCatalog.id,
        GrammarCatalog.native_language_code,
        GrammarCatalog.learning_language_code,
        GrammarCatalog.name,
    ).order_by(
        GrammarCatalog.native_language_code,
        GrammarCatalog.learning_language_code,
        GrammarCatalog.name,
    )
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


def _language_name_map(session: Session) -> dict[str, str]:
    stmt = select(Language.code, Language.name)
    out: dict[str, str] = {}
    for code, name in session.exec(stmt).all():
        c = str(code or "").strip().lower()
        if c:
            out[c] = str(name or c)
    return out


def _ordered_cefr_levels(session: Session) -> List[str]:
    rank = {level: i for i, level in enumerate(_CEFR_ORDER)}
    stmt = select(GrammarCatalog.cefr).where(catalog_is_latest_generation()).distinct()
    found: set[str] = set()
    for row in session.exec(stmt).all():
        v = first_scalar_column(row) if not isinstance(row, str) else row
        v = str(v or "").strip()
        if v:
            found.add(v)
    levels = list(_CEFR_ORDER) + sorted(
        (lv for lv in found if lv not in rank),
        key=str.lower,
    )
    return levels


def get_grammar_pair_overview(
    session: Session,
    *,
    cefr: str | List[str] | None = None,
    native_languages: List[str] | None = None,
    learning_languages: List[str] | None = None,
    models: List[str] | None = None,
) -> Tuple[
    List[Tuple[str, str, str, str, str, str, int, int, int, int, int, int]],
    List[str],
    List[Tuple[str, str]],
    List[Tuple[str, str]],
    List[str],
    dict[Tuple[str, str], ComboCoverage],
]:
    """Language-pair × CEFR coverage for the Guides tab.

    One row per native–learning pair and CEFR band. ``user_count`` is learners
    at that level or any later catalog band on the pair (an A2 learner also
    counts for A1); ``read_count``, lessons, articles, and quizzes are scoped
    to that pair+CEFR. Empty ``models`` means the latest generation.

    Returns (rows, cefr_levels, native_languages, learning_languages, models, coverage):
    coverage is (pair_key, cefr) -> ``guide_queue.ComboCoverage`` (lessons and quizzes by
    state, and what each generate button makes); each row is (pair_key, native_code, native_name, learning_code,
    learning_name, cefr, user_count, read_count, lesson_count, article_count,
    quiz_article_count, quiz_question_count).
    """
    cefr_values = {v.strip().upper() for v in _normalize_filter_values(cefr) if v.strip()}
    native_filter = {v.lower() for v in _normalize_filter_values(native_languages)}
    learning_filter = {v.lower() for v in _normalize_filter_values(learning_languages)}
    names = _language_name_map(session)
    pair_user_counts = user_counts_by_pair(session)
    generation = _generation_filter(models)

    catalog_stmt = select(
        GrammarCatalog.id,
        GrammarCatalog.native_language_code,
        GrammarCatalog.learning_language_code,
        GrammarCatalog.cefr,
        GrammarCatalog.text,
    ).where(generation)
    features: list[dict] = []
    catalog_stats: dict[tuple[str, str], list[int]] = {}
    catalog_stems: set[str] = set()
    for fid, native, learning, cefr_raw, text in session.exec(catalog_stmt).all():
        n = str(native or "").strip().lower()
        t = str(learning or "").strip().lower()
        if len(n) != 2 or len(t) != 2:
            continue
        stem = format_grammar_pair_stem(n, t)
        level = normalize_combo_cefr(cefr_raw)
        key = (stem, level)
        stats = catalog_stats.setdefault(key, [0, 0])
        stats[0] += 1
        if str(text or "").strip():
            stats[1] += 1
        catalog_stems.add(stem)
        features.append(
            {
                "id": int(fid),
                "native_language_code": n,
                "learning_language_code": t,
                "cefr": level,
            }
        )

    busyness = combo_busyness_for_features(session, features)
    attach_versions(session, features)
    # States against the current text model; the buttons make the latest generation only.
    coverage = combo_coverage(features, busyness, can_make=not _normalize_filter_values(models))

    quiz_stmt = (
        select(
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            GrammarCatalog.cefr,
            func.count(func.distinct(GrammarCatalog.id)),
            func.count(GrammarQuestion.id),
        )
        .select_from(GrammarCatalog)
        .join(GrammarQuestion, GrammarQuestion.grammar_catalog_id == GrammarCatalog.id)
        .where(generation)
        .group_by(
            GrammarCatalog.native_language_code,
            GrammarCatalog.learning_language_code,
            GrammarCatalog.cefr,
        )
    )
    quiz_counts: dict[tuple[str, str], tuple[int, int]] = {}
    for native, learning, cefr_raw, article_with_quiz, question_count in session.exec(
        quiz_stmt
    ).all():
        n = str(native or "").strip().lower()
        t = str(learning or "").strip().lower()
        if len(n) != 2 or len(t) != 2:
            continue
        quiz_counts[
            (format_grammar_pair_stem(n, t), normalize_combo_cefr(cefr_raw))
        ] = (
            int(article_with_quiz or 0),
            int(question_count or 0),
        )

    combo_keys: set[tuple[str, str]] = set(catalog_stats)
    combo_keys.update(key for key, stats in busyness.items() if stats.has_demand)
    for stem, count in pair_user_counts.items():
        if stem not in catalog_stems and int(count or 0) > 0:
            combo_keys.add((stem, "A1"))

    native_codes: set[str] = set()
    learning_codes: set[str] = set()
    for stem in set(pair_user_counts) | catalog_stems | {key[0] for key in combo_keys}:
        try:
            pair = parse_grammar_pair_stem(stem)
        except ValueError:
            continue
        native_codes.add(pair.native)
        learning_codes.add(pair.learning)

    rows: List[Tuple[str, str, str, str, str, str, int, int, int, int, int, int]] = []
    for stem, level in combo_keys:
        if cefr_values and level not in cefr_values:
            continue
        try:
            pair = parse_grammar_pair_stem(stem)
        except ValueError:
            continue
        if native_filter and pair.native not in native_filter:
            continue
        if learning_filter and pair.learning not in learning_filter:
            continue
        stats = busyness.get((stem, level)) or ComboBusyness(0, 0)
        users = int(stats.users)
        reads = int(stats.reads)
        if stem not in catalog_stems:
            users = int(pair_user_counts.get(stem, 0))
        lesson_count, article_count = catalog_stats.get((stem, level), (0, 0))
        quiz_article_count, quiz_question_count = quiz_counts.get((stem, level), (0, 0))
        rows.append(
            (
                stem,
                pair.native,
                names.get(pair.native, pair.native),
                pair.learning,
                names.get(pair.learning, pair.learning),
                level,
                users,
                reads,
                int(lesson_count),
                int(article_count),
                quiz_article_count,
                quiz_question_count,
            )
        )
    rows.sort(
        key=lambda r: combo_busyness_sort_key(r[0], r[5], r[6], r[7]),
    )

    def _lang_options(codes: set[str]) -> List[Tuple[str, str]]:
        return sorted(
            ((code, names.get(code, code)) for code in codes),
            key=lambda item: (item[1].lower(), item[0]),
        )

    return (
        rows,
        _ordered_cefr_levels(session),
        _lang_options(native_codes),
        _lang_options(learning_codes),
        _ordered_models(session),
        coverage,
    )
