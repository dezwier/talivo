"""OpenAI for Talivo, through the shared lfd-llm (learnfromdata shared/llm/SPEC.md).

One `LLM` per process, configured from the shared env names (OPENAI_API_KEY,
OPENAI_MODEL, ...). Every call lands in `lfd_llm_usage` with the feature that made it.
"""

from __future__ import annotations

from functools import lru_cache

from lfd_llm import LLM, UsageStore, usage_table
from sqlmodel import SQLModel

from app.core.database import engine

# On SQLModel's metadata too, so create_all (tests) and Alembic know the table.
usage_table(SQLModel.metadata)


@lru_cache
def get_llm() -> LLM:
    return LLM.from_env("talivo", store=UsageStore(engine))


# The longest answers (a course catalog level: up to 96 cards planned at once) take the model more
# than the default 2 minutes; three tries of 2 minutes each all timed out (en-lt, Dec 15).
SLOW_TIMEOUT_S = 600


@lru_cache
def get_slow_llm(timeout_s: float = SLOW_TIMEOUT_S, max_retries: int = 1) -> LLM:
    """As get_llm, for the few calls with a very long answer: 10 minutes (or ``timeout_s``),
    resent once after a time-out or a server error (``max_retries``)."""
    return LLM.from_env("talivo", store=UsageStore(engine), timeout=timeout_s, max_retries=max_retries)
