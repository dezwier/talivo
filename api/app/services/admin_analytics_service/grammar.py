"""Grammar catalog / article analytics aggregations."""
from typing import List, Tuple

from sqlalchemy import and_, case, desc, func, or_
from sqlalchemy.orm import aliased
from sqlmodel import Session, select

from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.language import Language
from app.models.models import Lemma
from app.models.user_grammar import UserGrammar
from app.services.admin_analytics_service._shared import first_scalar_column
from app.services.grammar_catalog_service.pair import parse_grammar_pair_stem
from app.services.lemma_script_service import build_default_script_text_subquery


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

    stmt_cefr = select(GrammarCatalog.cefr).distinct().order_by(GrammarCatalog.cefr)
    cefr_rows = session.exec(stmt_cefr).all()
    cefr_levels: List[str] = []
    for r in cefr_rows:
        v = first_scalar_column(r) if not isinstance(r, str) else r
        v = str(v).strip()
        if v and v not in cefr_levels:
            cefr_levels.append(v)

    stmt_names = select(GrammarCatalog.name).distinct()
    name_rows = session.exec(stmt_names).all()
    cat_set: set[str] = set()
    for r in name_rows:
        nm = first_scalar_column(r) if not isinstance(r, str) else r
        ck = grammar_category_key(str(nm))
        if ck:
            cat_set.add(ck)
    categories = sorted(cat_set, key=str.lower)

    return languages, cefr_levels, categories


def _catalog_filter_conditions(
    *,
    pair_keys: List[str] | None = None,
    cefr: str | None = None,
    category: str | None = None,
) -> list:
    conditions: list = []
    keys = [str(x).strip().lower() for x in (pair_keys or []) if str(x).strip()]
    pair_cond = _pair_filter_condition(keys) if keys else None
    if pair_cond is not None:
        conditions.append(pair_cond)
    cefr_f = str(cefr).strip() if cefr is not None else ""
    cat_f = str(category).strip() if category is not None else ""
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
    return conditions


def get_grammar_feature_lemma_counts(
    session: Session,
    *,
    languages: List[str] | None = None,
    primary_only: bool = False,
    cefr: str | None = None,
    category: str | None = None,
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
    cefr: str | None = None,
    category: str | None = None,
) -> List[Tuple[int, int, int, int]]:
    """Per grammar_catalog row: sum of user_grammar.total_read_seconds for all rows
    linked via grammar_article (all time), count of distinct users with
    total_read_seconds > 0, and count of user_grammar rows with is_favorite
    true (one per user×article locale). Same catalog filters as lemma counts.

    Returns tuples: grammar_catalog_id, total_read_seconds, reader_count, favorite_count.
    """
    conditions = _catalog_filter_conditions(
        pair_keys=languages,
        cefr=cefr,
        category=category,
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
