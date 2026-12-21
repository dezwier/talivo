"""Many cards in one model call: the bulk path of the ``vocab_lemma`` cron.

One prompt carries the static rules once and up to ``BATCH_SIZE`` cards of one language and
entry kind; the answer is split per card and each card goes through the same check and save as
the one-card path (``validate_and_store_lemma``). A few calls run at once.

Measured on gpt-6.1-terra (December 2026, A1 cards in Lithuanian and Dutch): 25 cards per call
were as accurate as one per call and used about 60% fewer tokens; 50 saved little more and made
each failed call cost more. Reasoning above "low" did not improve the result.
"""
from __future__ import annotations

import logging
from concurrent.futures import ThreadPoolExecutor
from contextvars import copy_context
from dataclasses import dataclass

from lfd_llm.client import LLMUnavailable
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Language
from app.services.ai_model_service import current_model
from app.services.lemma_service.generation import validate_and_store_lemma
from app.services.lemma_service.generation_context import (
    LemmaGenerationContext,
    load_lemma_generation_context,
)
from app.services.lemma_service.script import build_script_prompt_metadata
from app.services.llm_service import CARD_REASONING, add_usage, call_llm_json
from app.services.prompt_service import (
    build_lemma_dynamic_user_suffix,
    build_lemma_static_user_prefix,
)

logger = logging.getLogger(__name__)

BATCH_SIZE = 25
PARALLEL_CALLS = 4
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
    head = (
        f"{static_prefix}\n\n"
        f"BATCH: below the delimiter are {len(items)} separate cards, each after a line "
        "'### item <id>'. Apply every rule above to each card on its own; cards on nearby "
        "meanings may need different words. Return ONE JSON object "
        '{"items": [{"id": <id>, ...the JSON object described above for that card...}, ...]} '
        "with exactly one entry per card, in the same order."
    )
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
) -> tuple[set[int], dict | None]:
    """Generate and save the lemmas of ``cards`` in one language.

    Returns the concept ids that were saved and the summed token usage. Cards missing from the
    answer or failing the check are not in the set: the caller retries them one by one.
    Raises ``LLMUnavailable`` when OpenAI takes no calls at all (no credits, refused key).
    """
    if not cards:
        return set(), None
    with Session(engine) as session:
        language = session.get(Language, language_code)
        if language is None:
            raise ValueError(f"Invalid language code: {language_code}")
        scripts = build_script_prompt_metadata(session, language_code)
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

    jobs = []
    for entry_kind, items in by_kind.items():
        for start in range(0, len(items), max(1, batch_size)):
            chunk = items[start:start + batch_size]
            static_prefix = build_lemma_static_user_prefix(
                target_language=language_code,
                scripts=scripts,
                entry_kind=entry_kind,
                word_types={ctx.word_type for _, ctx in chunk if ctx.word_type},
                has_gender=language.has_gender,
                has_multiple_articles=language.has_multiple_articles,
            )
            jobs.append((entry_kind, static_prefix, chunk))

    done: set[int] = set()
    total_usage: dict | None = None
    with ThreadPoolExecutor(max_workers=max(1, parallel_calls)) as pool:
        futures = [
            pool.submit(copy_context().run, _run_chunk, language, kind, prefix, chunk, replace_existing, version_of)
            for kind, prefix, chunk in jobs
        ]
        for future in futures:
            chunk_done, usage = future.result()
            done |= chunk_done
            if usage:
                total_usage = add_usage(total_usage, usage)
    return done, total_usage
