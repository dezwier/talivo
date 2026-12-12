"""The Cards table's lemma model filter and the model list for its dropdown."""

from __future__ import annotations

from sqlalchemy import exists, select
from sqlmodel import Session

from app.models.models import Concept, Lemma, LemmaVersion
from app.schemas.admin.concepts import ConceptAdminDimensionsResponse
from app.services.ai_model_service import admin_models


def lemma_model_clause(values: list[str] | None, language_codes: list[str] | None):
    """``has:<model>`` / ``lacks:<model>`` values, all on one lemma of the concept (in the
    language filter's languages, when set): e.g. has:a + has:b = both, has:a + lacks:b = only a."""
    has, lacks = [], []
    for raw in values or []:
        kind, _, model = str(raw).partition(":")
        model = model.strip()
        if model and kind == "has":
            has.append(model)
        elif model and kind == "lacks":
            lacks.append(model)
    if not has and not lacks:
        return None
    conds = [Lemma.concept_id == Concept.id]
    langs = [str(c).strip().lower() for c in language_codes or [] if str(c).strip()]
    if langs:
        conds.append(Lemma.language_code.in_(langs))
    for model in has:
        conds.append(exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == model))
    for model in lacks:
        conds.append(~exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == model))
    return exists(select(1).where(*conds))


def concept_dimensions(session: Session) -> ConceptAdminDimensionsResponse:
    """The Cards table's filter values, with the admin's text models (newest first)."""
    from app.services.admin_concept_service import get_concept_filter_dimensions

    cefr_levels, word_types = get_concept_filter_dimensions(session)
    return ConceptAdminDimensionsResponse(
        cefr_levels=cefr_levels, word_types=word_types, text_models=admin_models("text"),
    )
