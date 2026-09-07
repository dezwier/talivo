"""Grammar catalog feature list queries."""

from sqlalchemy import func
from sqlmodel import Session, select

from app.models.grammar_catalog import GrammarCatalog, catalog_has_article
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.models import Concept, Lemma
from app.models.user_grammar import UserGrammar
from app.schemas.grammar_catalog import (
    GrammarCatalogFeatureResponse,
    GrammarCatalogListResponse,
)
from app.services.filter_service.queries import apply_user_id_filter
from app.services.grammar_catalog_service.catalog_version import (
    catalog_models_for_pair,
    ensure_user_catalog_pin,
    latest_catalog_model_for_pair,
    overlay_article_by_name,
)
from app.services.grammar_catalog_service.helpers import (
    feature_article_description,
    feature_article_favorite,
    feature_article_read,
    feature_article_title,
)
from app.services.lemma_service.script import build_default_script_text_subquery
from app.services.user_grammar_service import user_grammar_map_for_catalogs

__all__ = ["build_grammar_catalog_list_response"]


def build_grammar_catalog_list_response(
    session: Session,
    *,
    learning_language_code: str,
    native_language_code: str,
    user_id: int | None,
) -> GrammarCatalogListResponse:
    """List grammar catalog features with article metadata and lemma counts."""
    latest_model = latest_catalog_model_for_pair(
        session,
        native_language_code=native_language_code,
        learning_language_code=learning_language_code,
    )
    catalog_model = latest_model
    update_available = False
    if user_id is not None:
        pin = ensure_user_catalog_pin(
            session,
            user_id=user_id,
            native_language_code=native_language_code,
            learning_language_code=learning_language_code,
        )
        if pin is not None:
            catalog_model = pin.model
            update_available = bool(
                latest_model and pin.model != latest_model
            )
            session.commit()

    query = (
        select(GrammarCatalog)
        .where(GrammarCatalog.learning_language_code == learning_language_code)
        .where(GrammarCatalog.native_language_code == native_language_code)
        .order_by(func.coalesce(GrammarCatalog.step, 10**9).asc())
    )
    if catalog_model:
        query = query.where(GrammarCatalog.model == catalog_model)
    elif latest_model is None:
        query = query.where(False)
    features = session.exec(query).all()

    feature_ids: list[int] = [int(f.id) for f in features if f.id is not None]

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

    user_grammar_by_catalog_id: dict[int, UserGrammar] = {}
    if user_id is not None and feature_ids:
        user_grammar_by_catalog_id = user_grammar_map_for_catalogs(
            session,
            user_id=user_id,
            grammar_catalog_ids=feature_ids,
        )

    overlay_by_name = overlay_article_by_name(
        session,
        native_language_code=native_language_code,
        learning_language_code=learning_language_code,
        names=[f.name for f in features],
    )
    catalog_models = catalog_models_for_pair(
        session,
        native_language_code=native_language_code,
        learning_language_code=learning_language_code,
    )

    return GrammarCatalogListResponse(
        catalog_model=catalog_model,
        latest_catalog_model=latest_model,
        catalog_models=catalog_models,
        update_available=update_available,
        features=[
            GrammarCatalogFeatureResponse(
                id=int(f.id),
                name=f.name,
                cefr=f.cefr,
                step=f.step,
                article_title=feature_article_title(overlay_by_name.get(f.name, f)),
                article_description=feature_article_description(
                    overlay_by_name.get(f.name, f)
                ),
                lemma_count=lemma_count_by_catalog_id.get(int(f.id), 0) if f.id is not None else 0,
                article_read=feature_article_read(
                    f.id,
                    catalog_has_article(overlay_by_name.get(f.name, f)),
                    user_grammar_by_catalog_id,
                ),
                article_favorite=feature_article_favorite(
                    f.id,
                    catalog_has_article(overlay_by_name.get(f.name, f)),
                    user_grammar_by_catalog_id,
                ),
            )
            for f in features
        ]
    )
