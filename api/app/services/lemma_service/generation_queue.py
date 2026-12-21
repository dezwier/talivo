"""
Lemma generation, run by the worker for a queued "lemma" job (app/worker.py, app/core/jobs.py).
"""
import asyncio
import logging
from typing import Any, Dict, Optional

from sqlmodel import Session

from app.core.database import engine
from app.llm_config.versions import lemma_version
from app.models.models import User
from app.services.concept_service import log_concept_creation_for_quota
from app.services.lemma_service.generation_context import load_lemma_generation_context
from app.services.lemma_service.script import (
    build_script_prompt_metadata,
    validate_and_collect_script_texts,
)
from app.services.lemma_service.service import (
    create_or_update_lemma_from_llm_data,
    validate_language_codes,
    validate_llm_lemma_data,
)
from app.services.llm_service import (
    CARD_REASONING,
    LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
    call_llm_json,
)
from app.services.prompt_service import build_lemma_user_prompt

logger = logging.getLogger(__name__)

# asyncio.wait_for ceiling for one lemma generation: must exceed worst-case call_llm_json
# wall time (lfd-llm HTTP timeout per attempt, plus one JSON-parse retry).
LEMMA_GENERATION_TIMEOUT_SECONDS = 420


async def run_lemma_generation(
    term: str,
    target_language: str,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
    concept_id: Optional[int] = None,
    user_id: Optional[int] = None,
) -> tuple[Optional[Dict[str, Any]], Optional[str]]:
    """
    Run lemma generation (the worker's "lemma" job).
    Returns (result_dict, error_str); if error_str is not None, generation failed.
    """
    target_language_code = target_language.lower()
    with Session(engine) as session:
        generation_context = load_lemma_generation_context(
            session,
            concept_id=concept_id,
            term=term,
            description=description,
            attribution=attribution,
        )
    try:
        has_gender = False
        has_multiple_articles = False
        with Session(engine) as session:
            languages = validate_language_codes(session, [target_language_code])
            language = languages[0]
            has_gender = language.has_gender
            has_multiple_articles = language.has_multiple_articles
            script_prompt_metadata = build_script_prompt_metadata(session, target_language_code)
        # Always call LLM and overwrite; same behaviour for missing or existing lemma (replace_existing=True below)
        user_prompt = build_lemma_user_prompt(
            generation_context,
            target_language_code,
            scripts=script_prompt_metadata,
            has_gender=has_gender,
            has_multiple_articles=has_multiple_articles,
        )

        loop = asyncio.get_event_loop()
        try:
            llm_data, token_usage = await asyncio.wait_for(
                loop.run_in_executor(
                    None,
                    lambda: call_llm_json(
                        user_prompt,
                        feature="vocab_lemma",
                        user_id=user_id,
                        max_output_tokens=LEMMA_GENERATION_MAX_OUTPUT_TOKENS,
                        reasoning=CARD_REASONING,
                    ),
                ),
                timeout=LEMMA_GENERATION_TIMEOUT_SECONDS,
            )
        except asyncio.TimeoutError:
            raise Exception(
                f"Lemma generation timed out: the LLM did not respond within {LEMMA_GENERATION_TIMEOUT_SECONDS} seconds"
            ) from None

        llm_data = validate_llm_lemma_data(
            llm_data,
            target_language_code,
            has_gender=has_gender,
            has_multiple_articles=has_multiple_articles,
            expected_entry_kind=generation_context.entry_kind,
        )
        with Session(engine) as session:
            script_texts, default_script_code = validate_and_collect_script_texts(
                session=session,
                language_code=target_language_code,
                llm_data=llm_data,
            )
        from app.services.card_setup_service import is_card_setup_active

        schedule_gb_prefill = not is_card_setup_active(concept_id)
        charge_quota_on_success = False
        quota_user_id: int | None = None
        # A lemma made on its own (a regeneration, a language added) costs whoever asked for it
        # one quota unit. Inside a card setup it is free: the setup is charged once, when it
        # succeeds (else every language of a new card would charge again).
        if concept_id is not None and user_id is not None and schedule_gb_prefill:
            with Session(engine) as session:
                asker = session.get(User, user_id)
                if asker is not None and not asker.is_admin:
                    charge_quota_on_success = True
                    quota_user_id = user_id
        lemma = None
        if concept_id is not None:
            with Session(engine) as session:
                lemma = create_or_update_lemma_from_llm_data(
                    session=session,
                    concept_id=concept_id,
                    language_code=target_language_code,
                    llm_data=llm_data,
                    replace_existing=True,
                    schedule_grammar_breakdown_prefill_enabled=schedule_gb_prefill,
                    prompt_version=lemma_version(
                        target_language_code, generation_context, has_gender, has_multiple_articles,
                    ),
                    model=(token_usage or {}).get("model_name"),
                )
        # Audio is generated by the web process (GET /lemma-audio/{id} or POST generate)
        # so it writes to the volume; the worker often has no access to the same volume on Railway.
        if charge_quota_on_success and quota_user_id is not None:
            try:
                with Session(engine) as session:
                    log_concept_creation_for_quota(session, quota_user_id)
                    session.commit()
            except Exception as quota_err:
                logger.exception(
                    "Failed to log daily generation quota after lemma regen concept_id=%s: %s",
                    concept_id,
                    quota_err,
                )
        result = {
            'id': lemma.id if lemma is not None else None,
            'term': script_texts.get(default_script_code),
            'ipa': llm_data.get('ipa'),
            'description': llm_data.get('description'),
            'entry_kind': llm_data.get('entry_kind'),
            'lemma_word': llm_data.get('lemma_word'),
            'token_usage': token_usage,
        }
        return (result, None)
    except Exception as e:
        logger.error(f"run_lemma_generation failed: {e}", exc_info=True)
        return (None, str(e))
