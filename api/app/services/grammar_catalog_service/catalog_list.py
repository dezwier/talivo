"""Grammar catalog feature list queries."""

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.models import Concept, Lemma
from app.models.user_grammar import UserGrammar
from app.schemas.grammar_catalog import (
    GrammarCatalogFeatureResponse,
    GrammarCatalogListResponse,
)
from app.services.filter_service import apply_user_id_filter
from app.services.grammar_catalog_service.helpers import (
    feature_article_favorite,
    feature_article_read,
)
from app.services.lemma_script_service import build_default_script_text_subquery
from app.services.user_grammar_service import user_grammar_map_for_articles

__all__ = ["build_grammar_catalog_list_response"]


def _feature_description(
    feature: GrammarCatalog,
    article: GrammarArticle | None,
) -> str:
    """Prefer the LLM article blurb; otherwise the YAML native-language description."""
    if article is not None:
        text = str(article.description or "").strip()
        if text:
            return text
    return str(feature.description or "").strip()


def build_grammar_catalog_list_response(
    session: Session,
    *,
    learning_language_code: str,
    native_language_code: str,
    user_id: int | None,
) -> GrammarCatalogListResponse:
    """List grammar catalog features with article metadata and lemma counts."""
    features = session.exec(
        select(GrammarCatalog)
        .where(GrammarCatalog.learning_language_code == learning_language_code)
        .where(GrammarCatalog.native_language_code == native_language_code)
        .order_by(func.coalesce(GrammarCatalog.step, 10**9).asc())
    ).all()

    feature_ids: list[int] = [int(f.id) for f in features if f.id is not None]
    articles_by_catalog_id: dict[int, GrammarArticle] = {}
    if feature_ids:
        articles = session.exec(
            select(GrammarArticle)
            .where(GrammarArticle.language_code == native_language_code)
            .where(GrammarArticle.grammar_catalog_id.in_(feature_ids))
        ).all()
        articles_by_catalog_id = {int(a.grammar_catalog_id): a for a in articles}

    lemma_count_by_catalog_id: dict[int, int] = {}
    if feature_ids and user_id is not None:
        default_text_subquery = build_default_script_text_subquery([learning_language_code])
        visible_concepts_query = apply_user_id_filter(select(Concept), user_id)
        visible_concepts_subquery = visible_concepts_query.subquery()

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
            .where(Lemma.language_code == learning_language_code)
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
                id=int(f.id),
                name=f.name,
                cefr=f.cefr,
                step=f.step,
                article_title=(
                    articles_by_catalog_id.get(int(f.id)).title
                    if f.id is not None and articles_by_catalog_id.get(int(f.id)) is not None
                    else ''
                ),
                article_description=_feature_description(
                    f,
                    articles_by_catalog_id.get(int(f.id)) if f.id is not None else None,
                ),
                lemma_count=lemma_count_by_catalog_id.get(int(f.id), 0) if f.id is not None else 0,
                article_read=feature_article_read(
                    f.id,
                    articles_by_catalog_id,
                    user_grammar_by_article_id,
                ),
                article_favorite=feature_article_favorite(
                    f.id,
                    articles_by_catalog_id,
                    user_grammar_by_article_id,
                ),
            )
            for f in features
        ]
    )
