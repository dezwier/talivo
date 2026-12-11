"""Endpoint-facing orchestration helpers for lemma routes."""
from typing import List, Optional

from sqlmodel import Session, select

from app.core.exceptions import NotFoundError
from app.models.models import Concept, Lemma, User
from app.schemas.lemma import LemmaWithUserDataResponse
from app.services.ai_model_service import user_model_order
from app.services.lemma_service.response import attach_grammar_tags, build_lemma_response
from app.services.lemma_service.script import build_lemma_script_payloads
from app.services.lemma_service.service import validate_language_codes


def list_lemmas(
    session: Session,
    *,
    skip: int,
    limit: int,
    concept_id: Optional[int],
    language_code: Optional[str],
):
    """Return paginated LemmaResponse payloads with script payloads attached."""
    query = select(Lemma)

    if concept_id is not None:
        query = query.where(Lemma.concept_id == concept_id)

    if language_code is not None:
        query = query.where(Lemma.language_code == language_code.lower())

    lemmas = session.exec(
        query.offset(skip).limit(limit).order_by(Lemma.created_at.desc())
    ).all()
    script_payloads = build_lemma_script_payloads(
        session, [lemma.id for lemma in lemmas if lemma.id is not None]
    )
    return [
        build_lemma_response(lemma, script_payloads.get(lemma.id, []))
        for lemma in lemmas
    ]


def list_lemmas_by_concept_id(
    session: Session,
    *,
    concept_id: int,
    native_language_code: Optional[str],
    current_user: Optional[User],
    include_hidden_scripts: bool = False,
) -> List[LemmaWithUserDataResponse]:
    """Return lemmas for a concept with grammar tags for the native language."""
    concept = session.get(Concept, concept_id)
    if not concept:
        raise NotFoundError("Concept not found")

    lemmas = session.exec(
        select(Lemma)
        .where(Lemma.concept_id == concept_id)
        .order_by(Lemma.created_at.desc())
    ).all()

    native_code = (native_language_code or "").strip().lower()
    if native_code:
        validate_language_codes(session, [native_code])
    elif current_user is not None:
        native_code = (current_user.lang_native or "").strip().lower()

    return attach_grammar_tags(
        session,
        lemmas,
        native_code,
        include_hidden_scripts=include_hidden_scripts,
        text_order=user_model_order(current_user, "text"),
    )
