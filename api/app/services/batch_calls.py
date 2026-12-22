"""The model calls of the bulk paths (many lemmas or breakdowns per call): a few at once, with
time for a slow answer, and what a call left out asked again in small groups.
"""
from __future__ import annotations

from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor, as_completed
from contextvars import copy_context
from typing import Any

from app.services.llm_service import add_usage

BATCH_SIZE = 25
PARALLEL_CALLS = 4
# What a batch left out goes again in groups of this many, at once like the batches.
RETRY_SIZE = 5
# A batch of 25 takes 20-50 s, but close to 3 minutes when OpenAI is slow (18 tokens/s on
# Dec 22, 2026): under the default 2 minutes it was cut off and started over, three times. A call
# with a time-out of its own is resent once (``call_llm_json``).
BATCH_TIMEOUT_S = 240


def chunks(items: list, size: int) -> list[list]:
    size = max(1, size)
    return [items[start:start + size] for start in range(0, len(items), size)]


def run_calls(
    call: Callable[..., tuple[set, dict | None]],
    jobs: list[tuple],
    *,
    parallel_calls: int = PARALLEL_CALLS,
    should_stop: Callable[[], bool] | None = None,
) -> tuple[set, dict | None]:
    """``call(*job)`` for every job, ``parallel_calls`` at once: what they made and their summed
    usage. ``should_stop`` is asked before each call starts and after each one ends (an admin run
    shows with it that it is alive); once true, no further call starts."""
    done: set = set()
    usage: dict[str, Any] | None = None
    if not jobs:
        return done, usage

    def one(*job: Any) -> tuple[set, dict | None]:
        if should_stop is not None and should_stop():
            return set(), None
        return call(*job)

    with ThreadPoolExecutor(max_workers=max(1, parallel_calls)) as pool:
        for future in as_completed([pool.submit(copy_context().run, one, *job) for job in jobs]):
            made, call_usage = future.result()
            done |= made
            if call_usage:
                usage = add_usage(usage, call_usage)
            if should_stop is not None:
                should_stop()
    return done, usage


def run_batches(
    call: Callable[..., tuple[set, dict | None]],
    jobs_for: Callable[[set | None, int], list[tuple]],
    *,
    batch_size: int = BATCH_SIZE,
    parallel_calls: int = PARALLEL_CALLS,
    should_stop: Callable[[], bool] | None = None,
) -> tuple[set, dict | None]:
    """The batches, then what they left out in groups of ``RETRY_SIZE``. ``jobs_for(done, size)``
    lists the calls for what is not in ``done`` (None: the first round, everything)."""
    done, usage = run_calls(call, jobs_for(None, batch_size), parallel_calls=parallel_calls, should_stop=should_stop)
    if should_stop is not None and should_stop():
        return done, usage
    retried, retry_usage = run_calls(
        call, jobs_for(done, min(batch_size, RETRY_SIZE)), parallel_calls=parallel_calls, should_stop=should_stop,
    )
    if retry_usage:
        calls = retry_usage["llm_calls"] + (usage or {}).get("llm_calls", 0)
        usage = {**add_usage(usage, retry_usage), "llm_calls": calls}
    return done | retried, usage
