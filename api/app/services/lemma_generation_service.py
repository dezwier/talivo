"""
Lemma generation service.

Holds the synchronous batch-generation routine used by both the lemma
generation HTTP endpoint and the `lemma_prefill` cron. Living in the service
layer keeps the cron (and other non-HTTP callers) from importing from the
endpoint module.
"""
from __future__ import annotations

import logging
import os

from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.models import Language
from app.models.topic import Topic
from app.schemas.lemma import (
    GenerateLemmaResponse,
    GenerateLemmasBatchResponse,
    JobStatusResponse,
)
from app.services.concept_service import log_concept_creation_for_quota
from app.services.lemma_script_service import (
    build_script_prompt_metadata,
    validate_and_collect_script_texts,
)
from app.services.lemma_service import (
    create_or_update_lemma_from_llm_data,
    validate_llm_lemma_data,
)
from app.services.llm_service import (
    LEMMA_GENERATION_HTTP_TIMEOUT_SECONDS,
    LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
    call_gemini_api,
)
from app.services.prompt_service import (
    generate_lemma_system_instruction,
    generate_lemma_user_prompt,
)

logger = logging.getLogger(__name__)


def should_generate_audio() -> bool:
    """Generate audio only outside local/dev environments."""
    env = (os.getenv("ENVIRONMENT", "production") or "").strip().lower()
    return env not in ("development", "dev", "local")


def _result_to_generate_lemma_response(result_data: dict) -> GenerateLemmaResponse:
    """Map a job-store ``result`` dict back into the schema model."""
    return GenerateLemmaResponse(
        term=result_data.get("term"),
        ipa=result_data.get("ipa"),
        description=result_data.get("description"),
        entry_kind=result_data.get("entry_kind"),
        lemma_word=result_data.get("lemma_word"),
        token_usage=result_data.get("token_usage"),
    )


def job_record_to_response(job_status: dict) -> JobStatusResponse:
    """Convert a single ``app.services.job_queue`` record into a ``JobStatusResponse``.

    ``status == "not_found"`` records are reported via empty ``term`` /
    ``target_language`` / ``created_at`` strings to match historical behavior
    of the batch-status endpoint.
    """
    if job_status.get("status") == "not_found":
        return JobStatusResponse(
            job_id=job_status["job_id"],
            status="not_found",
            term="",
            target_language="",
            created_at="",
            started_at=None,
            completed_at=None,
            result=None,
            error=None,
        )

    result = None
    if job_status.get("result"):
        result = _result_to_generate_lemma_response(job_status["result"])

    return JobStatusResponse(
        job_id=job_status["job_id"],
        status=job_status["status"],
        term=job_status["term"],
        target_language=job_status["target_language"],
        created_at=job_status["created_at"],
        started_at=job_status.get("started_at"),
        completed_at=job_status.get("completed_at"),
        result=result,
        error=job_status.get("error"),
    )


def run_batch_lemma_generation_sync(
    term: str,
    target_language_codes: list,
    description: str | None,
    attribution: str | None,
    concept_id: int | None,
    user_id: int | None = None,
    notify_card_ready: bool = True,
    generate_audio: bool = True,
    schedule_grammar_breakdown_prefill_enabled: bool = True,
) -> GenerateLemmasBatchResponse:
    """Sync batch lemma generation (run in a thread pool so the API event loop is not blocked).

    Quota is only passed when the concept already had lemmas (caller checks);
    initial fill is part of creation.
    """
    # Local import to avoid a circular import (HTTPException is only used here for the type).
    from fastapi import HTTPException

    if concept_id is not None and user_id is not None:
        try:
            with Session(engine) as session:
                log_concept_creation_for_quota(session, user_id)
                session.commit()
            logger.info(
                "Logged concept creation for quota (concept_id=%s, user_id=%s)",
                concept_id,
                user_id,
            )
        except Exception as e:
            logger.exception("Failed to log concept creation for quota: %s", e)
            raise

    topic_description = None
    if concept_id is not None:
        with Session(engine) as session:
            concept_topic = session.exec(
                select(ConceptTopic).where(ConceptTopic.concept_id == concept_id).limit(1)
            ).first()
            if concept_topic:
                topic = session.get(Topic, concept_topic.topic_id)
                if topic and topic.description and topic.description.strip():
                    topic_description = topic.description.strip()

    generated_lemmas = []
    total_prompt_tokens = 0
    total_output_tokens = 0
    total_cost_usd = 0.0
    model_name = None
    for target_language_code in target_language_codes:
        try:
            with Session(engine) as session:
                language = session.get(Language, target_language_code)
                if language is None:
                    raise ValueError(f"Invalid language code: {target_language_code}")
                script_prompt_metadata = build_script_prompt_metadata(session, target_language_code)
            system_instruction = generate_lemma_system_instruction(
                term=term,
                description=description,
                attribution=attribution,
                topic_description=topic_description,
                has_gender=language.has_gender,
                has_multiple_articles=language.has_multiple_articles,
            )
            user_prompt = generate_lemma_user_prompt(
                target_language=target_language_code,
                scripts=script_prompt_metadata,
                has_gender=language.has_gender,
                has_multiple_articles=language.has_multiple_articles,
            )
            llm_data, token_usage = call_gemini_api(
                prompt=user_prompt,
                system_instruction=system_instruction,
                max_output_tokens=LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
                timeout_seconds=LEMMA_GENERATION_HTTP_TIMEOUT_SECONDS,
                log_context=f"concept_id={concept_id} term={term!r} language={target_language_code}",
            )
            total_prompt_tokens += token_usage.get('prompt_tokens', 0)
            total_output_tokens += token_usage.get('output_tokens', 0)
            total_cost_usd += token_usage.get('cost_usd', 0.0)
            if model_name is None:
                model_name = token_usage.get('model_name', settings.gemini_model)
            try:
                validate_llm_lemma_data(
                    llm_data,
                    target_language_code,
                    has_gender=language.has_gender,
                    has_multiple_articles=language.has_multiple_articles,
                )
            except ValueError as e:
                logger.error(f"Validation error for {target_language_code}: {str(e)}")
                continue
            with Session(engine) as session:
                script_texts, default_script_code = validate_and_collect_script_texts(
                    session=session,
                    language_code=target_language_code,
                    llm_data=llm_data,
                )
            if concept_id is not None:
                with Session(engine) as session:
                    try:
                        lemma = create_or_update_lemma_from_llm_data(
                            session=session,
                            concept_id=concept_id,
                            language_code=target_language_code,
                            llm_data=llm_data,
                            replace_existing=True,
                            schedule_grammar_breakdown_prefill_enabled=schedule_grammar_breakdown_prefill_enabled,
                        )
                        if generate_audio and should_generate_audio():
                            try:
                                from app.services.audio_service import generate_and_store_lemma_audio
                                generate_and_store_lemma_audio(session, lemma)
                            except Exception as audio_err:
                                logger.warning(
                                    "Failed to generate audio for lemma %s (%s): %s",
                                    lemma.id, target_language_code, audio_err,
                                )
                    except HTTPException:
                        raise
                    except Exception as e:
                        logger.error(f"Failed to save lemma for language {target_language_code}: {str(e)}")
                        continue
            generated_lemmas.append(GenerateLemmaResponse(
                term=script_texts.get(default_script_code),
                ipa=llm_data.get('ipa'),
                description=llm_data.get('description'),
                entry_kind=llm_data.get('entry_kind'),
                lemma_word=llm_data.get('lemma_word'),
                token_usage=token_usage
            ))
        except Exception as e:
            logger.error(f"Failed to generate lemma for language {target_language_code}: {str(e)}")
    logger.info(f"Batch lemma generation completed. Generated {len(generated_lemmas)}/{len(target_language_codes)} lemmas. Cost: ${total_cost_usd:.6f}")
    # Write card_ready notification and send push when ready (same as queue path).
    # Suppressed when notify_card_ready is false (e.g. dictionary batch run uses batch_ready only).
    if notify_card_ready and concept_id is not None and generated_lemmas:
        try:
            from app.services.push_service import send_card_ready_push
            with Session(engine) as session:
                send_card_ready_push(session, concept_id, term)
        except Exception as push_err:
            logger.warning("Notification/push after batch lemma completion failed: %s", push_err)
    return GenerateLemmasBatchResponse(
        lemmas=generated_lemmas,
        total_token_usage={
            'prompt_tokens': total_prompt_tokens,
            'output_tokens': total_output_tokens,
            'total_tokens': total_prompt_tokens + total_output_tokens,
            'cost_usd': total_cost_usd,
            'model_name': model_name or settings.gemini_model
        }
    )
