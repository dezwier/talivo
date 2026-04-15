"""
Grammar catalog endpoints for listing grammar features and fetching localized articles.

This is used by the Learn tab Grammar catalog UI.
"""

# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlmodel import Session, select
from sqlalchemy import func

from app.core.database import get_session
from app.core.security import get_current_user, get_current_user_optional
from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.models import Concept, Lemma, User
from app.models.user_grammar import UserGrammar
from app.services.filter_service import apply_user_id_filter
from app.schemas.grammar_catalog import (
    GrammarArticleFavoriteBody,
    GrammarArticleReadBody,
    GrammarArticleResponse,
    GrammarCatalogFeatureResponse,
    GrammarCatalogListResponse,
    GrammarReadingProgressResponse,
    GrammarTaggedLemmaResponse,
    GrammarTaggedLemmasResponse,
)
from app.services.user_grammar_service import (
    article_read_from_row,
    reading_start,
    reading_stop,
    set_article_read,
    set_favorite,
    user_grammar_map_for_articles,
)
from app.services.lemma_service import validate_language_codes
from app.services.lemma_script_service import build_default_script_text_subquery

router = APIRouter(prefix="/grammar-catalog", tags=["grammar-catalog"])

# Grammar article example carousel: at most this many lemmas (primary first, then confidence).
_TAGGED_LEMMAS_ARTICLE_MAX = 10


def _feature_article_read(
    feature_id: int | None,
    articles_by_catalog_id: dict[int, GrammarArticle],
    user_grammar_by_article_id: dict[int, UserGrammar],
) -> bool:
    if feature_id is None:
        return False
    art = articles_by_catalog_id.get(int(feature_id))
    if art is None or art.id is None:
        return False
    ug = user_grammar_by_article_id.get(int(art.id))
    if ug is None:
        return False
    return article_read_from_row(ug)


def _feature_article_favorite(
    feature_id: int | None,
    articles_by_catalog_id: dict[int, GrammarArticle],
    user_grammar_by_article_id: dict[int, UserGrammar],
) -> bool:
    if feature_id is None:
        return False
    art = articles_by_catalog_id.get(int(feature_id))
    if art is None or art.id is None:
        return False
    ug = user_grammar_by_article_id.get(int(art.id))
    if ug is None:
        return False
    return bool(ug.is_favorite)


@router.get("", response_model=GrammarCatalogListResponse)
async def get_grammar_catalog_features(
    learning_language_code: str = Query(
        ...,
        min_length=2,
        max_length=8,
        description="Learning language code (matches grammar_catalog.language_code)",
    ),
    native_language_code: str = Query(
        ...,
        min_length=2,
        max_length=8,
        description="Native language code (matches grammar_article.language_code)",
    ),
    current_user: User | None = Depends(get_current_user_optional),
    session: Session = Depends(get_session),
):
    """
    List grammar catalog features for the requested learning language.

    Returns features sorted by `step` (YAML order), with null steps ordered last.
    """
    code = learning_language_code.strip().lower()
    native_code = native_language_code.strip().lower()
    validate_language_codes(session, [code, native_code])

    features = session.exec(
        select(GrammarCatalog)
        .where(GrammarCatalog.language_code == code)
        .order_by(func.coalesce(GrammarCatalog.step, 10**9).asc())
    ).all()

    feature_ids: list[int] = [int(f.id) for f in features if f.id is not None]
    articles_by_catalog_id: dict[int, GrammarArticle] = {}
    if feature_ids:
        articles = session.exec(
            select(GrammarArticle)
            .where(GrammarArticle.language_code == native_code)
            .where(GrammarArticle.grammar_catalog_id.in_(feature_ids))
        ).all()
        articles_by_catalog_id = {int(a.grammar_catalog_id): a for a in articles}

    lemma_count_by_catalog_id: dict[int, int] = {}
    user_id = int(current_user.id) if current_user is not None and current_user.id is not None else None
    if feature_ids and user_id is not None:
        default_text_subquery = build_default_script_text_subquery([code])
        # Build a concept visibility predicate consistent with Dictionary:
        # own concepts + subscribed/shared topic concepts (see apply_user_id_filter).
        visible_concepts_query = apply_user_id_filter(select(Concept), user_id)
        visible_concepts_subquery = visible_concepts_query.subquery()

        # Count grammar-tagged lemmas for each catalog feature, restricted to:
        # - tagged link exists (grammar_tag)
        # - lemma is in the requested learning language and has a non-empty term
        # - lemma's concept is visible to the user
        count_rows = session.exec(
            select(
                GrammarCatalogLemma.grammar_catalog_id.label("grammar_catalog_id"),
                func.count(func.distinct(Lemma.id)).label("lemma_count"),
            )
            .select_from(GrammarCatalogLemma)
            .join(Lemma, Lemma.id == GrammarCatalogLemma.lemma_id)
            .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
            .join(visible_concepts_subquery, visible_concepts_subquery.c.id == Lemma.concept_id)
            .where(GrammarCatalogLemma.grammar_catalog_id.in_(feature_ids))
            .where(Lemma.language_code == code)
            .group_by(GrammarCatalogLemma.grammar_catalog_id)
        ).all()
        lemma_count_by_catalog_id = {
            int(r.grammar_catalog_id): int(r.lemma_count or 0) for r in count_rows
        }

    user_grammar_by_article_id: dict[int, UserGrammar] = {}
    if user_id is not None and articles_by_catalog_id:
        article_ids = [int(a.id) for a in articles_by_catalog_id.values() if a.id is not None]
        user_grammar_by_article_id = user_grammar_map_for_articles(
            session,
            user_id=user_id,
            grammar_article_ids=article_ids,
        )

    return GrammarCatalogListResponse(
        features=[
            GrammarCatalogFeatureResponse(
                id=int(f.id),  # `id` should always exist for persisted rows
                name=f.name,
                cefr=f.cefr,
                step=f.step,
                article_title=(
                    articles_by_catalog_id.get(int(f.id)).title
                    if f.id is not None and articles_by_catalog_id.get(int(f.id)) is not None
                    else ''
                ),
                article_description=(
                    articles_by_catalog_id.get(int(f.id)).description
                    if f.id is not None and articles_by_catalog_id.get(int(f.id)) is not None
                    else ''
                ),
                lemma_count=lemma_count_by_catalog_id.get(int(f.id), 0) if f.id is not None else 0,
                article_read=_feature_article_read(
                    f.id,
                    articles_by_catalog_id,
                    user_grammar_by_article_id,
                ),
                article_favorite=_feature_article_favorite(
                    f.id,
                    articles_by_catalog_id,
                    user_grammar_by_article_id,
                ),
            )
            for f in features
        ]
    )


@router.post(
    "/articles/{grammar_article_id}/reading/start",
    response_model=GrammarReadingProgressResponse,
)
async def post_grammar_reading_start(
    grammar_article_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Begin or continue a reading segment for this grammar article (authenticated)."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        row, _created = reading_start(
            session,
            user_id=uid,
            grammar_article_id=grammar_article_id,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar article not found") from None
    return GrammarReadingProgressResponse(
        grammar_article_id=grammar_article_id,
        total_read_seconds=row.total_read_seconds,
        article_read=article_read_from_row(row),
    )


@router.post(
    "/articles/{grammar_article_id}/reading/stop",
    response_model=GrammarReadingProgressResponse,
)
async def post_grammar_reading_stop(
    grammar_article_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """End the current reading segment (authenticated)."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    row = reading_stop(
        session,
        user_id=uid,
        grammar_article_id=grammar_article_id,
    )
    if row is None:
        art = session.get(GrammarArticle, grammar_article_id)
        if art is None:
            raise HTTPException(status_code=404, detail="Grammar article not found")
        return GrammarReadingProgressResponse(
            grammar_article_id=grammar_article_id,
            total_read_seconds=0,
            article_read=False,
        )
    return GrammarReadingProgressResponse(
        grammar_article_id=grammar_article_id,
        total_read_seconds=row.total_read_seconds,
        article_read=article_read_from_row(row),
    )


@router.patch("/articles/{grammar_article_id}/favorite", response_model=GrammarReadingProgressResponse)
async def patch_grammar_article_favorite(
    grammar_article_id: int,
    body: GrammarArticleFavoriteBody,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Set favorite on this grammar article (authenticated)."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        row = set_favorite(
            session,
            user_id=uid,
            grammar_article_id=grammar_article_id,
            is_favorite=body.is_favorite,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar article not found") from None
    return GrammarReadingProgressResponse(
        grammar_article_id=grammar_article_id,
        total_read_seconds=row.total_read_seconds,
        article_read=article_read_from_row(row),
    )


@router.patch("/articles/{grammar_article_id}/read", response_model=GrammarReadingProgressResponse)
async def patch_grammar_article_read(
    grammar_article_id: int,
    body: GrammarArticleReadBody,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """Mark grammar article read or unread (authenticated)."""
    uid = int(current_user.id) if current_user.id is not None else None
    if uid is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")
    try:
        row = set_article_read(
            session,
            user_id=uid,
            grammar_article_id=grammar_article_id,
            is_read=body.is_read,
        )
    except ValueError:
        raise HTTPException(status_code=404, detail="Grammar article not found") from None
    if row is None:
        return GrammarReadingProgressResponse(
            grammar_article_id=grammar_article_id,
            total_read_seconds=0,
            article_read=False,
        )
    return GrammarReadingProgressResponse(
        grammar_article_id=grammar_article_id,
        total_read_seconds=row.total_read_seconds,
        article_read=article_read_from_row(row),
    )


@router.get("/{grammar_catalog_id}/article", response_model=GrammarArticleResponse)
async def get_grammar_article(
    grammar_catalog_id: int,
    language_code: str = Query(
        ...,
        min_length=2,
        max_length=8,
        description="Native language code (matches grammar_article.language_code)",
    ),
    session: Session = Depends(get_session),
    current_user: User | None = Depends(get_current_user_optional),
):
    """Fetch the localized grammar article for a given grammar catalog feature."""
    code = language_code.strip().lower()
    validate_language_codes(session, [code])

    article = session.exec(
        select(GrammarArticle).where(
            GrammarArticle.grammar_catalog_id == grammar_catalog_id,
            GrammarArticle.language_code == code,
        )
    ).first()

    if article is None:
        raise HTTPException(status_code=404, detail="Grammar article not found")

    total_read = 0
    read_flag = False
    if current_user is not None and current_user.id is not None and article.id is not None:
        ug_map = user_grammar_map_for_articles(
            session,
            user_id=int(current_user.id),
            grammar_article_ids=[int(article.id)],
        )
        ug = ug_map.get(int(article.id))
        if ug is not None:
            total_read = int(ug.total_read_seconds)
            read_flag = article_read_from_row(ug)

    return GrammarArticleResponse(
        id=int(article.id) if article.id is not None else 0,
        title=article.title,
        description=article.description,
        text=article.text,
        total_read_seconds=total_read,
        article_read=read_flag,
    )


@router.get(
    "/{grammar_catalog_id}/tagged-lemmas",
    response_model=GrammarTaggedLemmasResponse,
)
async def get_tagged_lemmas_for_grammar_feature(
    grammar_catalog_id: int,
    session: Session = Depends(get_session),
    current_user: User | None = Depends(get_current_user_optional),
):
    """
    Return tagged lemmas for the grammar article example carousel (at most ten).

    Sorted by primary tag first, then confidence descending, then lemma id for ties.

    "Access" matches Dictionary-style concept visibility (own concepts + subscribed/shared topics).
    """
    if current_user is None or current_user.id is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required",
        )

    feature = session.get(GrammarCatalog, grammar_catalog_id)
    if feature is None:
        raise HTTPException(status_code=404, detail="Grammar feature not found")

    learning_code = (feature.language_code or "").strip().lower()
    if not learning_code:
        return GrammarTaggedLemmasResponse(count=0, lemmas=[])

    user_id = int(current_user.id)
    visible_concepts_query = apply_user_id_filter(select(Concept), user_id)
    visible_concepts_subquery = visible_concepts_query.subquery()
    default_text_subquery = build_default_script_text_subquery([learning_code])

    rows = session.exec(
        select(
            Lemma.id.label("lemma_id"),
            Lemma.concept_id.label("concept_id"),
            default_text_subquery.c.default_text.label("term"),
            Lemma.language_code.label("language_code"),
            GrammarCatalogLemma.confidence_score.label("confidence_score"),
            GrammarCatalogLemma.is_primary.label("is_primary"),
        )
        .select_from(GrammarCatalogLemma)
        .join(Lemma, Lemma.id == GrammarCatalogLemma.lemma_id)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .join(visible_concepts_subquery, visible_concepts_subquery.c.id == Lemma.concept_id)
        .where(GrammarCatalogLemma.grammar_catalog_id == grammar_catalog_id)
        .where(Lemma.language_code == learning_code)
    ).all()

    def _row_key(r: object) -> tuple[int, float, int]:
        primary = bool(getattr(r, "is_primary", False))
        conf = float(getattr(r, "confidence_score", 0.0) or 0.0)
        lid = int(getattr(r, "lemma_id", 0) or 0)
        # Primary first (0 before 1), then confidence descending, then stable lemma id.
        return (0 if primary else 1, -conf, lid)

    ordered_rows = sorted(rows, key=_row_key)[:_TAGGED_LEMMAS_ARTICLE_MAX]

    lemmas = [
        GrammarTaggedLemmaResponse(
            lemma_id=int(r.lemma_id),
            concept_id=int(r.concept_id),
            term=str(r.term or ""),
            language_code=str(r.language_code or ""),
        )
        for r in ordered_rows
    ]
    return GrammarTaggedLemmasResponse(count=len(lemmas), lemmas=lemmas)

