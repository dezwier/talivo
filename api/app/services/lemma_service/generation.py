"""
Lemma generation service.

Holds the synchronous batch-generation routine used by both the lemma
generation HTTP endpoint and the `vocab_lemma` cron. Living in the service
layer keeps the cron (and other non-HTTP callers) from importing from the
endpoint module.
"""
from __future__ import annotations

import logging
import os

from sqlmodel import Session

from app.core.database import engine
from app.llm_config.versions import lemma_version
from app.models.models import Language
from app.schemas.lemma import (
    GenerateLemmaResponse,
    GenerateLemmasBatchResponse,
    JobStatusResponse,
)
from app.services.ai_model_service import current_model
from app.services.concept_service import log_concept_creation_for_quota
from app.services.lemma_service.generation_context import load_lemma_generation_context
from app.services.lemma_service.script import (
    build_script_prompt_metadata,
    validate_and_collect_script_texts,
)
from app.services.lemma_service.service import (
    _sanitize_word_script_texts,
    create_or_update_lemma_from_llm_data,
    validate_llm_lemma_data,
)
from app.services.lemma_service.versions import content_from_llm, store_version
from app.services.llm_service import (
    CARD_REASONING,
    LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
    add_usage,
    call_llm_json,
)
from app.services.prompt_service import build_lemma_user_prompt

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
    """Convert a single ``app.services.job_queue.queue`` record into a ``JobStatusResponse``.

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
        # .get: other job kinds (audio, image) share the queue and have no term.
        term=job_status.get("term") or "",
        target_language=job_status.get("target_language") or "",
        created_at=job_status.get("created_at") or "",
        started_at=job_status.get("started_at"),
        completed_at=job_status.get("completed_at"),
        result=result,
        error=job_status.get("error"),
    )


def validate_and_store_lemma(
    llm_data: dict,
    *,
    language: Language,
    entry_kind: str,
    concept_id: int | None,
    made_by: str,
    prompt_version: str | None = None,
    replace_existing: bool = True,
    schedule_grammar_breakdown_prefill_enabled: bool = True,
    generate_audio: bool = True,
    version_of_lemma_id: int | None = None,
) -> tuple[dict, dict, str] | None:
    """Check one model answer and save it: the lemma, or with ``version_of_lemma_id`` only its version.

    Returns ``(llm_data, script_texts, default_script_code)``, or None when the answer is invalid or
    could not be saved. Shared by the one-card path and the batched prefill.
    """
    language_code = language.code
    try:
        llm_data = validate_llm_lemma_data(
            llm_data,
            language_code,
            has_gender=language.has_gender,
            has_multiple_articles=language.has_multiple_articles,
            expected_entry_kind=entry_kind,
        )
    except ValueError as e:
        logger.error(f"Validation error for {language_code}: {str(e)}")
        return None
    with Session(engine) as session:
        script_texts, default_script_code = validate_and_collect_script_texts(
            session=session,
            language_code=language_code,
            llm_data=llm_data,
        )
    if version_of_lemma_id is not None:
        # Same article stripping as the canonical path (create_or_update_lemma_from_llm_data).
        script_texts = _sanitize_word_script_texts(
            script_texts=script_texts,
            entry_kind=llm_data["entry_kind"],
            lemma_word_data=llm_data.get("lemma_word"),
        )
        with Session(engine) as session:
            content = content_from_llm(session, llm_data, script_texts)
            store_version(session, version_of_lemma_id, made_by, content, prompt_version=prompt_version)
            # A word that changed keeps no clip of the old word: made again on its next play.
            from app.services.lemma_service.audio_clips import delete_stale_clips

            delete_stale_clips(session, [version_of_lemma_id])
            session.commit()
    elif concept_id is not None:
        with Session(engine) as session:
            try:
                lemma = create_or_update_lemma_from_llm_data(
                    session=session,
                    concept_id=concept_id,
                    language_code=language_code,
                    llm_data=llm_data,
                    replace_existing=replace_existing,
                    schedule_grammar_breakdown_prefill_enabled=schedule_grammar_breakdown_prefill_enabled,
                    model=made_by, prompt_version=prompt_version,
                )
                if generate_audio and should_generate_audio():
                    try:
                        from app.services.audio_service import (
                            generate_and_store_lemma_audio,
                            language_has_tts_support,
                        )
                        if language_has_tts_support(language_code):
                            generate_and_store_lemma_audio(session, lemma)
                            session.commit()  # the clip's row; nothing else commits this session
                    except Exception as audio_err:
                        logger.warning(
                            "Failed to generate audio for lemma %s (%s): %s",
                            lemma.id, language_code, audio_err,
                        )
                try:
                    # Made again with another word: no clip of the old word stays (it is made
                    # again from the new one on its next play).
                    from app.services.lemma_service.audio_clips import delete_stale_clips

                    if delete_stale_clips(session, [lemma.id]):
                        session.commit()
                except Exception as stale_err:
                    session.rollback()
                    logger.warning("Failed to remove stale audio of lemma %s: %s", lemma.id, stale_err)
            except Exception as e:
                logger.error(f"Failed to save lemma for language {language_code}: {str(e)}")
                return None
    return llm_data, script_texts, default_script_code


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
    replace_existing: bool = True,
    version_of_lemma_id: int | None = None,
) -> GenerateLemmasBatchResponse:
    """Sync batch lemma generation (run in a thread pool so the API event loop is not blocked).

    Each result is kept as the version of the model that made it. With ``version_of_lemma_id``
    (the rerun, one language) only that lemma's version is stored: its canonical rows, id and
    user progress stay untouched.

    Quota is only passed when the concept already had lemmas (caller checks);
    initial fill is part of creation.
    """
    with Session(engine) as session:
        generation_context = load_lemma_generation_context(
            session,
            concept_id=concept_id,
            term=term,
            description=description,
            attribution=attribution,
        )

    generated_lemmas = []
    total_usage: dict | None = None
    for target_language_code in target_language_codes:
        try:
            with Session(engine) as session:
                language = session.get(Language, target_language_code)
                if language is None:
                    raise ValueError(f"Invalid language code: {target_language_code}")
                script_prompt_metadata = build_script_prompt_metadata(session, target_language_code)
            user_prompt = build_lemma_user_prompt(
                generation_context,
                target_language_code,
                scripts=script_prompt_metadata,
                has_gender=language.has_gender,
                has_multiple_articles=language.has_multiple_articles,
            )
            llm_data, token_usage = call_llm_json(
                user_prompt,
                feature="vocab_lemma",
                user_id=user_id,
                max_output_tokens=LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
                reasoning=CARD_REASONING,
                log_context=(
                    f"concept_id={concept_id} term={generation_context.term!r} "
                    f"language={target_language_code} entry_kind={generation_context.entry_kind}"
                ),
            )
            total_usage = add_usage(total_usage, token_usage)
            stored = validate_and_store_lemma(
                llm_data,
                language=language,
                entry_kind=generation_context.entry_kind,
                prompt_version=lemma_version(
                    language.code, generation_context, language.has_gender, language.has_multiple_articles,
                ),
                concept_id=concept_id,
                made_by=(token_usage or {}).get("model_name") or current_model("text"),
                replace_existing=replace_existing,
                schedule_grammar_breakdown_prefill_enabled=schedule_grammar_breakdown_prefill_enabled,
                generate_audio=generate_audio,
                version_of_lemma_id=version_of_lemma_id,
            )
            if stored is None:
                continue
            llm_data, script_texts, default_script_code = stored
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
    logger.info(
        "Batch lemma generation completed. Generated %s/%s lemmas. Cost: $%.6f (llm_calls=%s)",
        len(generated_lemmas),
        len(target_language_codes),
        (total_usage or {}).get("cost_usd", 0.0),
        (total_usage or {}).get("llm_calls", 0),
    )
    if (
        concept_id is not None
        and user_id is not None
        and len(generated_lemmas) == len(target_language_codes)
        and len(target_language_codes) > 0
    ):
        try:
            with Session(engine) as session:
                log_concept_creation_for_quota(session, user_id)
                session.commit()
            logger.info(
                "Logged concept creation quota after sync batch concept_id=%s user_id=%s",
                concept_id,
                user_id,
            )
        except Exception as e:
            logger.exception("Failed to log quota after sync batch: %s", e)
    return GenerateLemmasBatchResponse(
        lemmas=generated_lemmas,
        total_token_usage={
            **(total_usage or {"llm_calls": 0}),
            'languages_in_batch': len(target_language_codes),
        }
    )
