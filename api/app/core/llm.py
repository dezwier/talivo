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
