"""
Grammar catalog endpoints for listing grammar features and fetching localized articles.

This is used by the Learn tab Grammar catalog UI.
"""

# pyright: reportAttributeAccessIssue=false
# pyright: reportCallIssue=false
# pyright: reportArgumentType=false

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlmodel import Session, select
from sqlalchemy import func

from app.core.database import get_session
from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.schemas.grammar_catalog import (
    GrammarArticleResponse,
    GrammarCatalogFeatureResponse,
    GrammarCatalogListResponse,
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

