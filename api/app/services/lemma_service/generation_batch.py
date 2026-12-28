"""Many cards in one model call: the bulk path of the ``vocab_lemma`` cron.

One prompt carries the static rules once and up to ``BATCH_SIZE`` cards of one language and
entry kind; the answer is split per card and each card goes through the same check and save as
the one-card path (``validate_and_store_lemma``). A few calls run at once, and what they left
out goes again in small groups (``batch_calls``).

Measured on gpt-6.1-terra (December 2026, A1 cards in Lithuanian and Dutch): 25 cards per call
were as accurate as one per call and used about 60% fewer tokens; 50 saved little more and made
each failed call cost more. Reasoning above "low" did not improve the result.
"""
from __future__ import annotations

import logging
from collections.abc import Callable
from dataclasses import dataclass

from lfd_llm.client import LLMUnavailable
from sqlmodel import Session

from app.core.database import engine
from app.llm_config.versions import lemma_version
from app.models.models import Language
from app.services.ai_model_service import current_model
from app.services.batch_calls import (
    BATCH_SIZE,
    BATCH_TIMEOUT_S,
    PARALLEL_CALLS,
    chunks,
    run_batches,
)
from app.services.lemma_service.generation import validate_and_store_lemma
from app.services.lemma_service.generation_context import (
    LemmaGenerationContext,
    load_lemma_generation_context,
)
from app.services.lemma_service.script import build_script_prompt_metadata
from app.services.llm_service import CARD_REASONING, call_llm_json
from app.services.prompt_service import (
    build_lemma_dynamic_user_suffix,
    build_lemma_static_user_prefix,
    lemma_batch_instructions,
)

logger = logging.getLogger(__name__)

_OUTPUT_TOKENS_PER_CARD = 600
_OUTPUT_TOKENS_BASE = 4000


@dataclass(frozen=True)
class BatchCard:
    concept_id: int
    term: str
    description: str | None = None
    attribution: str | None = None
    # Set: the lemma exists and only gets the current model's version (rows, ids, progress stay).
    version_of_lemma_id: int | None = None


def build_batch_prompt(
    static_prefix: str,
    items: list[tuple[int, LemmaGenerationContext]],
    target_language: str,
) -> str:
    """The static rules once, then every card under its own ``### item <id>`` heading."""
    head = f"{static_prefix}\n\n{lemma_batch_instructions(len(items))}"
    body = "\n\n".join(
        f"### item {item_id}\n{build_lemma_dynamic_user_suffix(context, target_language)}"
        for item_id, context in items
    )
    return f"{head}\n\n---\n\n{body}"


def split_batch_answer(answer: object) -> dict[int, dict]:
    """``{"items": [{"id": .., ...}]}`` -> ``{id: card}``; entries without a usable id are dropped."""
    entries = answer.get("items") if isinstance(answer, dict) else None
    out: dict[int, dict] = {}
    for entry in entries if isinstance(entries, list) else []:
        if not isinstance(entry, dict):
            continue
        card = dict(entry)
        try:
            item_id = int(card.pop("id"))
        except (KeyError, TypeError, ValueError):
            continue
        out.setdefault(item_id, card)
    return out


def _run_chunk(
    language: Language,
    entry_kind: str,
    static_prefix: str,
    chunk: list[tuple[int, LemmaGenerationContext]],
    replace_existing: bool,
    version_of: dict[int, int | None],
) -> tuple[set[int], dict | None]:
    prompt = build_batch_prompt(static_prefix, chunk, language.code)
    try:
        answer, usage = call_llm_json(
            prompt,
            feature="vocab_lemma",
            max_output_tokens=_OUTPUT_TOKENS_BASE + _OUTPUT_TOKENS_PER_CARD * len(chunk),
            reasoning=CARD_REASONING,
            timeout_s=BATCH_TIMEOUT_S,
            log_context=f"batch language={language.code} cards={len(chunk)}",
        )
    except LLMUnavailable:
        raise  # no credits or a refused key: no card can be made, the caller stops the run
    except Exception as e:
        logger.warning("lemma batch call failed (%s, %s cards): %s", language.code, len(chunk), e)
        return set(), None
    cards = split_batch_answer(answer)
    made_by = (usage or {}).get("model_name") or current_model("text")
    done: set[int] = set()
    for concept_id, _context in chunk:
        card = cards.get(concept_id)
        if card is None:
            continue
        stored = validate_and_store_lemma(
            card,
            language=language,
            entry_kind=entry_kind,
            concept_id=concept_id,
            made_by=made_by,
            prompt_version=lemma_version(
                language.code, _context, language.has_gender, language.has_multiple_articles, batch=True,
            ),
            replace_existing=replace_existing,
            schedule_grammar_breakdown_prefill_enabled=False,
            generate_audio=False,
            version_of_lemma_id=version_of.get(concept_id),
        )
        if stored is not None:
            done.add(concept_id)
    return done, usage


def generate_lemmas_batched_sync(
    language_code: str,
    cards: list[BatchCard],
    *,
    replace_existing: bool = True,
    batch_size: int = BATCH_SIZE,
    parallel_calls: int = PARALLEL_CALLS,
    should_stop: Callable[[], bool] | None = None,
) -> tuple[set[int], dict | None]:
    """Generate and save the lemmas of ``cards`` in one language.

    Returns the concept ids that were saved and the summed token usage. Cards missing from the
    answer or failing the check get a second call in small groups; one that is still not in the
    set, or was the only one left, is for the caller to retry on its own.
    Raises ``LLMUnavailable`` when OpenAI takes no calls at all (no credits, refused key).
    """
    if not cards:
        return set(), None
    with Session(engine) as session:
        language = session.get(Language, language_code)
        if language is None:
            raise ValueError(f"Invalid language code: {language_code}")
        scripts = build_script_prompt_metadata(session, language_code)
    # A session of its own: loading a context can commit, which would expire ``language``.
    with Session(engine) as session:
        contexts = [
            (
                card.concept_id,
                load_lemma_generation_context(
                    session,
                    concept_id=card.concept_id,
                    term=card.term,
                    description=card.description,
                    attribution=card.attribution,
                ),
            )
            for card in cards
        ]

    version_of = {card.concept_id: card.version_of_lemma_id for card in cards}
    by_kind: dict[str, list[tuple[int, LemmaGenerationContext]]] = {}
    for item in contexts:
        by_kind.setdefault(item[1].entry_kind, []).append(item)

    def jobs_for(done: set[int] | None, size: int) -> list[tuple]:
        jobs = []
        for entry_kind, items in by_kind.items():
            left = items if done is None else [item for item in items if item[0] not in done]
            if done is not None and len(left) < 2:
                continue
            for chunk in chunks(left, size):
                static_prefix = build_lemma_static_user_prefix(
                    target_language=language_code,
                    scripts=scripts,
                    entry_kind=entry_kind,
                    word_types={ctx.word_type for _, ctx in chunk if ctx.word_type},
                    has_gender=language.has_gender,
                    has_multiple_articles=language.has_multiple_articles,
                )
                jobs.append((language, entry_kind, static_prefix, chunk, replace_existing, version_of))
        return jobs

    return run_batches(
        _run_chunk, jobs_for, batch_size=batch_size, parallel_calls=parallel_calls, should_stop=should_stop,
    )
