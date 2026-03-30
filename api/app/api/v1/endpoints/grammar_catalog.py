"""
Grammar catalog endpoints for listing grammar features and fetching localized articles.

This is used by the Learn tab Grammar catalog UI.
"""

# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlmodel import Session, select
from sqlalchemy import func, or_

from app.core.database import get_session
from app.core.security import get_current_user_optional
from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.models import Concept, Lemma, User
from app.services.filter_service import apply_user_id_filter
from app.schemas.grammar_catalog import (
    GrammarArticleResponse,
    GrammarCatalogFeatureResponse,
    GrammarCatalogListResponse,
    GrammarTaggedLemmaResponse,
    GrammarTaggedLemmasResponse,
)
from app.services.lemma_service import validate_language_codes

router = APIRouter(prefix="/grammar-catalog", tags=["grammar-catalog"])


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
            .join(visible_concepts_subquery, visible_concepts_subquery.c.id == Lemma.concept_id)
            .where(GrammarCatalogLemma.grammar_catalog_id.in_(feature_ids))
            .where(Lemma.language_code == code)
            .where(Lemma.term.isnot(None))
            .where(func.length(func.trim(Lemma.term)) > 0)
            .group_by(GrammarCatalogLemma.grammar_catalog_id)
        ).all()
        lemma_count_by_catalog_id = {
            int(r.grammar_catalog_id): int(r.lemma_count or 0) for r in count_rows
        }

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
            )
            for f in features
        ]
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

    return GrammarArticleResponse(
        title=article.title,
        description=article.description,
        text=article.text,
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
    Return the list of tagged lemmas the current user has access to for a grammar feature.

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

    rows = session.exec(
        select(
            Lemma.id.label("lemma_id"),
            Lemma.concept_id.label("concept_id"),
            Lemma.term.label("term"),
            Lemma.language_code.label("language_code"),
        )
        .select_from(GrammarCatalogLemma)
        .join(Lemma, Lemma.id == GrammarCatalogLemma.lemma_id)
        .join(visible_concepts_subquery, visible_concepts_subquery.c.id == Lemma.concept_id)
        .where(GrammarCatalogLemma.grammar_catalog_id == grammar_catalog_id)
        .where(Lemma.language_code == learning_code)
        .where(Lemma.term.isnot(None))
        .where(func.length(func.trim(Lemma.term)) > 0)
        .order_by(
            GrammarCatalogLemma.confidence_score.desc(),
            Lemma.id.asc(),
        )
    ).all()

    lemmas = [
        GrammarTaggedLemmaResponse(
            lemma_id=int(r.lemma_id),
            concept_id=int(r.concept_id),
            term=str(r.term or ""),
            language_code=str(r.language_code or ""),
        )
        for r in rows
    ]
    return GrammarTaggedLemmasResponse(count=len(lemmas), lemmas=lemmas)

