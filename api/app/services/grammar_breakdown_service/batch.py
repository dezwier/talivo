"""Many grammar breakdowns in one model call: the bulk path of ``vocab_breakdown``.

One prompt carries the rules once and up to ``BATCH_SIZE`` lemmas of one language pair and entry
kind; each answer is parsed and stored like the one-by-one path (``parse_llm_breakdown``,
``store_breakdown``). A few calls run at once, and what they left out goes again in small groups
(``batch_calls``).

Measured on gpt-6.1-terra (December 2026, 100 A1 words): one-by-one answers came back empty for
20–28% of words, batches of 25 for none, at about 85% fewer tokens per word; giving each word the
card's meaning kept the notes on that sense.
"""
from __future__ import annotations

import logging
from collections.abc import Callable

from sqlmodel import Session, select

from app.core.database import engine
from app.llm_config.versions import breakdown_version
from app.models.models import Lemma
from app.services.ai_model_service import current_model
from app.services.batch_calls import (
    BATCH_SIZE,
    BATCH_TIMEOUT_S,
    PARALLEL_CALLS,
    chunks,
    run_batches,
)
from app.services.breakdown_visibility import newest_text_clause
from app.services.generation_models import writer
from app.services.grammar_breakdown_service.service import (
    GRAMMAR_BREAKDOWN_MAX_OUTPUT_TOKENS,
    _parse_valid_breakdown_items,
    _versions,
    breakdown_source,
    lemma_entry_kind_str,
    parse_llm_breakdown,
    store_breakdown,
)
from app.services.lemma_service.word_details import VariantNote
from app.services.llm_service import CARD_REASONING, call_llm_json
from app.services.prompt_service import build_grammar_breakdown_batch_prompt

logger = logging.getLogger(__name__)

_OUTPUT_TOKENS_PER_ITEM = 400

Pair = tuple[int, str]  # (lemma_id, explanation language)


def split_breakdown_batch_answer(answer: object, entry_kind: str) -> dict[int, object]:
    """``{"items": [{"id": .., "notes"|"groups": [...]}]}`` -> ``{id: list}``."""
    key = "notes" if entry_kind == "word" else "groups"
    entries = answer.get("items") if isinstance(answer, dict) else None
    out: dict[int, object] = {}
    for entry in entries if isinstance(entries, list) else []:
        if not isinstance(entry, dict):
            continue
        try:
            item_id = int(entry.get("id"))
        except (TypeError, ValueError):
            continue
        out.setdefault(item_id, entry.get(key))
    return out


def _run_chunk(
    lemma_language: str,
    explanation_language: str,
    entry_kind: str,
    chunk: list[tuple[int, str, str | None, VariantNote | None]],
    overwrite: bool = False,
) -> tuple[set[Pair], dict | None]:
    prompt = build_grammar_breakdown_batch_prompt(
        chunk,
        entry_kind=entry_kind,
        phrase_language_code=lemma_language,
        explanation_language_code=explanation_language,
    )
    try:
        answer, usage = call_llm_json(
            prompt,
            feature="vocab_breakdown",
            max_output_tokens=GRAMMAR_BREAKDOWN_MAX_OUTPUT_TOKENS + _OUTPUT_TOKENS_PER_ITEM * len(chunk),
            reasoning=CARD_REASONING,
            timeout_s=BATCH_TIMEOUT_S,
        )
    except Exception as e:
        logger.warning("grammar breakdown batch failed (%s->%s, %s items): %s",
                       lemma_language, explanation_language, len(chunk), e)
        return set(), None
    made_by = str((usage or {}).get("model_name") or writer("vocab_breakdown") or current_model("text"))
    by_id = split_breakdown_batch_answer(answer, entry_kind)
    done: set[Pair] = set()
    for lemma_id, _text, _meaning, _note in chunk:
        try:
            items = parse_llm_breakdown(by_id.get(lemma_id), entry_kind)
            with Session(engine) as session:
                store_breakdown(session, lemma_id, explanation_language, entry_kind, items, current_model("text"),
                                generated_by=made_by, replace=overwrite, prompt_version=breakdown_version(
                                    lemma_language, explanation_language, entry_kind, _note, batch=True,
                                ))
                session.commit()
            done.add((lemma_id, explanation_language))
        except Exception as e:
            logger.info("grammar breakdown batch item lemma_id=%s left for retry: %s", lemma_id, e)
    return done, usage


def generate_breakdowns_batched(
    pairs: list[Pair],
    *,
    batch_size: int = BATCH_SIZE,
    parallel_calls: int = PARALLEL_CALLS,
    overwrite: bool = False,
    should_stop: Callable[[], bool] | None = None,
) -> tuple[set[Pair], dict | None]:
    """Generate and store the current model's breakdown for each ``(lemma_id, explanation language)``;
    with ``overwrite`` also where it has one, which the new one replaces (the admin's rerun).

    Returns the pairs that now have one (already present counts) and the summed token usage. A pair
    left out of an answer or unusable gets a second call in small groups; one that is still not in
    the set, or was the only one left, is for the caller to retry on its own.
    """
    model = current_model("text")
    done: set[Pair] = set()
    groups: dict[tuple[str, str, str], list[tuple[int, str, str | None, VariantNote | None]]] = {}
    with Session(engine) as session:
        for lemma_id, explanation_language in pairs:
            explanation_language = explanation_language.lower().strip()
            lemma = session.get(Lemma, lemma_id)
            if lemma is None or lemma.language_code.lower() == explanation_language:
                continue
            if not session.exec(select(newest_text_clause(lemma.id))).one():
                continue  # only an older model wrote it: notes made now would not be shown
            kind = lemma_entry_kind_str(lemma.entry_kind)
            current = [] if overwrite else [
                v for v in _versions(session, lemma_id, explanation_language) if v.model == model
            ]
            if any(_parse_valid_breakdown_items(v.explanation, kind) is not None for v in current):
                done.add((lemma_id, explanation_language))
                continue
            if current:
                continue  # an unusable row of this model: the one-by-one path replaces it
            try:
                text, meaning, note = breakdown_source(session, lemma, model)
            except ValueError:
                continue
            key = (lemma.language_code.lower(), explanation_language, kind)
            groups.setdefault(key, []).append((lemma_id, text, meaning, note))

    def jobs_for(made: set[Pair] | None, size: int) -> list[tuple]:
        jobs = []
        for (lang, expl, kind), items in groups.items():
            left = items if made is None else [item for item in items if (item[0], expl) not in made]
            if made is not None and len(left) < 2:
                continue
            jobs += [(lang, expl, kind, chunk, overwrite) for chunk in chunks(left, size)]
        return jobs

    made, usage = run_batches(
        _run_chunk, jobs_for, batch_size=batch_size, parallel_calls=parallel_calls, should_stop=should_stop,
    )
    return done | made, usage
