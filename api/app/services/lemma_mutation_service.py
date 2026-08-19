"""Create, read, update orchestration for lemma editor flows."""

import logging
from datetime import datetime
from typing import Optional

from fastapi import HTTPException, status
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.models.enums import LemmaEntryKind
from app.models.models import Concept, Lemma, User
from app.schemas.concept import CreateConceptJobResponse, CreateConceptRequest
from app.schemas.lemma import CreateLemmaRequest, LemmaResponse, UpdateLemmaRequest
from app.services.concept_service import create_concept_response, user_can_edit_concept
from app.services.lemma_generation_context import load_lemma_generation_context
from app.services.grammar_breakdown_card_prefill import schedule_grammar_breakdown_prefill
from app.services.grammar_breakdown_service import delete_all_breakdowns_for_lemma
from app.services import job_queue as jq
from app.services.lemma_response_service import build_lemma_response
from app.services.lemma_script_service import (
    build_default_script_text_subquery,
    build_lemma_script_payloads,
    get_default_script_text_for_lemma,
    normalize_script_text_request,
    upsert_default_script_text_for_language,
    upsert_lemma_scripts,
    validate_and_collect_script_texts,
)
from app.services.lemma_service import find_concept_by_term, validate_language_codes
from app.utils.ipa import normalize_ipa
from app.utils.text_utils import ensure_capitalized, ensure_description_capitalized, normalize_lemma_term

logger = logging.getLogger(__name__)


def _kind_value(raw) -> str:
    if raw is None:
        return ""
    return str(raw.value if hasattr(raw, "value") else raw).strip().lower()


def entry_kind_for_new_lemma(session: Session, concept: Concept) -> LemmaEntryKind:
    """Same kind LLM generation would use; never the bare column default.

    Typed editor creates do not classify. They copy the card's kind:
    sibling lemmas first, then ``concept.word_type`` (non-empty → word).
    """
    if concept.id is not None:
        sibling_kinds = {
            _kind_value(kind)
            for kind in session.exec(
                select(Lemma.entry_kind).where(Lemma.concept_id == concept.id)
            ).all()
            if kind is not None
        }
        if LemmaEntryKind.WORD.value in sibling_kinds:
            return LemmaEntryKind.WORD
        if LemmaEntryKind.PHRASE.value in sibling_kinds:
            return LemmaEntryKind.PHRASE
    term = (concept.term or "").strip() or "x"
    context = load_lemma_generation_context(
        session,
        concept_id=concept.id,
        term=term,
    )
    return LemmaEntryKind.WORD if context.is_word else LemmaEntryKind.SENTENCE


def get_lemma_by_id(session: Session, lemma_id: int) -> LemmaResponse:
    """Load a lemma by id or raise 404."""
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Lemma not found",
        )
    return build_lemma_response(
        lemma,
        build_lemma_script_payloads(session, [lemma.id]).get(lemma.id, []),
    )


def create_lemma_for_editor(
    session: Session,
    *,
    request: CreateLemmaRequest,
    current_user: User,
) -> LemmaResponse:
    """Create a user-provided lemma on an existing concept."""
    concept = session.get(Concept, request.concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Concept not found",
        )
    if not user_can_edit_concept(session, request.concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Concept does not belong to you",
        )
    validate_language_codes(session, [request.language_code.lower()])
    request_script_texts = normalize_script_text_request(request.script_texts)
    script_payload_dict = {
        "term": request.translation,
        "scripts": request_script_texts,
    }
    normalized_script_texts, _default_script_code = validate_and_collect_script_texts(
        session=session,
        language_code=request.language_code.lower(),
        llm_data=script_payload_dict,
    )
    lemma = Lemma(
        concept_id=request.concept_id,
        language_code=request.language_code.lower(),
        ipa=normalize_ipa(request.ipa),
        description=ensure_description_capitalized((request.description or "").strip()) or None,
        entry_kind=entry_kind_for_new_lemma(session, concept),
        status="active",
        source="user",
    )
    try:
        session.add(lemma)
        session.flush()
        upsert_lemma_scripts(session, lemma.id, normalized_script_texts)
        session.commit()
        session.refresh(lemma)
    except IntegrityError as error:
        session.rollback()
        error_str = str(error).lower()
        if "unique constraint" in error_str or "uq_lemma_concept_language_term" in str(error):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="A lemma for this concept and language already exists with the same phrase",
            ) from error
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Failed to create lemma",
        ) from error
    if lemma.id is not None:
        schedule_grammar_breakdown_prefill(lemma.id)
    return build_lemma_response(
        lemma,
        build_lemma_script_payloads(session, [lemma.id]).get(lemma.id, []),
    )


def update_lemma_for_editor(
    session: Session,
    *,
    lemma_id: int,
    request: UpdateLemmaRequest,
    current_user: User,
) -> LemmaResponse:
    """Update lemma translation, scripts, description, or IPA."""
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Lemma not found",
        )
    if not user_can_edit_concept(session, lemma.concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Concept does not belong to you",
        )

    normalized_script_texts: dict[str, str] | None = None
    default_script_code: str | None = None
    new_term: str | None = None
    if request.script_texts is not None:
        request_script_texts = normalize_script_text_request(request.script_texts)
        current_default_text = (
            get_default_script_text_for_lemma(session, lemma.id)
            if lemma.id is not None
            else None
        )
        payload = {
            "term": request.translation or current_default_text,
            "scripts": request_script_texts,
        }
        normalized_script_texts, default_script_code = validate_and_collect_script_texts(
            session=session,
            language_code=lemma.language_code,
            llm_data=payload,
        )

    if request.translation is not None:
        new_term = normalize_lemma_term(request.translation)
        new_term = ensure_capitalized(new_term)

        default_text_subquery = build_default_script_text_subquery([lemma.language_code])
        existing_lemma = session.exec(
            select(Lemma)
            .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
            .where(
                Lemma.concept_id == lemma.concept_id,
                Lemma.language_code == lemma.language_code,
                func.lower(func.trim(default_text_subquery.c.default_text)) == new_term.lower(),
                Lemma.id != lemma_id,
            )
        ).first()

        if existing_lemma:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=(
                    "A lemma with the same concept_id, language_code, and term already exists "
                    f"(lemma_id: {existing_lemma.id})"
                ),
            )

        lemma.updated_at = datetime.utcnow()
        lemma.updated_by_user_id = current_user.id
    elif normalized_script_texts is not None and default_script_code is not None:
        default_text = normalized_script_texts.get(default_script_code)
        if default_text:
            lemma.updated_at = datetime.utcnow()
            lemma.updated_by_user_id = current_user.id

    if request.description is not None:
        normalized_description = request.description.strip()
        lemma.description = (
            ensure_description_capitalized(normalized_description) if normalized_description else None
        )
        lemma.updated_at = datetime.utcnow()
        lemma.updated_by_user_id = current_user.id

    if "ipa" in request.model_fields_set:
        lemma.ipa = normalize_ipa(request.ipa)
        lemma.updated_at = datetime.utcnow()
        lemma.updated_by_user_id = current_user.id

    grammar_breakdown_surface_changed = (
        request.translation is not None
        or request.script_texts is not None
        or request.description is not None
    )

    try:
        session.add(lemma)
        if normalized_script_texts is not None:
            upsert_lemma_scripts(session, lemma.id, normalized_script_texts)
        elif request.translation is not None:
            upsert_default_script_text_for_language(
                session=session,
                lemma_id=lemma.id,
                language_code=lemma.language_code,
                text=new_term or "",
            )
        if grammar_breakdown_surface_changed and lemma.id is not None:
            delete_all_breakdowns_for_lemma(session, lemma.id)
        session.commit()
        session.refresh(lemma)
    except IntegrityError as error:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Failed to update lemma: duplicate constraint violation",
        ) from error

    if grammar_breakdown_surface_changed and lemma.id is not None:
        schedule_grammar_breakdown_prefill(lemma.id)

    return build_lemma_response(
        lemma,
        build_lemma_script_payloads(session, [lemma.id]).get(lemma.id, []),
    )


async def enqueue_lemma_generation_for_concept(
    *,
    request: CreateConceptRequest,
    session: Session,
    redis,
) -> CreateConceptJobResponse:
    """Enqueue async lemma generation jobs for an existing concept."""
    term_stripped = request.term.strip()
    if not term_stripped:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Term cannot be empty",
        )

    if not request.languages or len(request.languages) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one language must be specified",
        )

    language_codes = [lang.lower() for lang in request.languages]
    validate_language_codes(session, language_codes)

    concept = find_concept_by_term(session, term_stripped, request.user_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=(
                f"No concept found with term '{term_stripped}'. "
                "Please create the concept first."
            ),
        )

    logger.info(
        "Found concept %s for term '%s' (user_id=%s, has_description=%s)",
        concept.id,
        term_stripped,
        concept.user_id,
        concept.description is not None,
    )

    description_for_llm = (
        concept.description
        if concept.description and concept.description.strip()
        else request.core_meaning_en
    )
    attribution_for_llm = (
        concept.attribution.strip()
        if concept.attribution and concept.attribution.strip()
        else None
    )

    job_ids = []
    for lang_code in language_codes:
        try:
            job_id = await jq.enqueue_lemma_job(
                redis,
                term=term_stripped,
                target_language=lang_code,
                description=description_for_llm,
                attribution=attribution_for_llm,
                concept_id=concept.id,
            )
            job_ids.append(job_id)
            logger.info(
                "Enqueued job %s for concept %s, language %s",
                job_id,
                concept.id,
                lang_code,
            )
        except Exception as error:
            logger.error(
                "Error enqueueing job for concept %s, language %s: %s",
                concept.id,
                lang_code,
                str(error),
            )
            continue

    if not job_ids:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to enqueue any lemma generation jobs",
        )

    logger.info("Enqueued %s jobs for concept %s", len(job_ids), concept.id)

    concept_response = create_concept_response(concept, session)

    return CreateConceptJobResponse(
        concept=concept_response,
        job_ids=job_ids,
        total_jobs=len(job_ids),
        message=(
            f"Enqueued {len(job_ids)} lemma generation jobs. "
            "Use /lemmas/status-batch to check progress."
        ),
    )
