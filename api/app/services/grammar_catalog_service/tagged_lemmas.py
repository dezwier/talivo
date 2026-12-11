"""Tagged lemma carousel queries for grammar catalog features."""

from sqlmodel import Session, select

from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.models import Concept, Lemma, User
from app.schemas.grammar_catalog import (
    GrammarTaggedLemmaResponse,
    GrammarTaggedLemmasResponse,
)
from app.services.ai_model_service import user_model_order
from app.services.filter_service.queries import apply_user_id_filter
from app.services.image_service.versions import concept_image_urls
from app.services.lemma_service.script import build_default_script_text_subquery

__all__ = ["TAGGED_LEMMAS_ARTICLE_MAX", "build_tagged_lemmas_response"]

TAGGED_LEMMAS_ARTICLE_MAX = 10


def _row_sort_key(row: object) -> tuple[int, float, int]:
    primary = bool(getattr(row, "is_primary", False))
    conf = float(getattr(row, "confidence_score", 0.0) or 0.0)
    lid = int(getattr(row, "lemma_id", 0) or 0)
    return (0 if primary else 1, -conf, lid)


def build_tagged_lemmas_response(
    session: Session,
    *,
    grammar_catalog_id: int,
    user_id: int,
) -> GrammarTaggedLemmasResponse:
    """Return tagged lemmas for the grammar article example carousel."""
    feature = session.get(GrammarCatalog, grammar_catalog_id)
    if feature is None:
        raise ValueError("Grammar feature not found")

    learning_code = (feature.learning_language_code or "").strip().lower()
    if not learning_code:
        return GrammarTaggedLemmasResponse(count=0, lemmas=[])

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

    ordered_rows = sorted(rows, key=_row_sort_key)[:TAGGED_LEMMAS_ARTICLE_MAX]
    image_urls = concept_image_urls(
        session,
        [int(r.concept_id) for r in ordered_rows],
        user_model_order(session.get(User, user_id), "image"),
    )

    lemmas = [
        GrammarTaggedLemmaResponse(
            lemma_id=int(r.lemma_id),
            concept_id=int(r.concept_id),
            term=str(r.term or ""),
            language_code=str(r.language_code or ""),
            image_url=image_urls.get(int(r.concept_id)),
        )
        for r in ordered_rows
    ]
    return GrammarTaggedLemmasResponse(count=len(lemmas), lemmas=lemmas)
