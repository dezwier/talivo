"""
LLM calls for Talivo: OpenAI through the shared lfd-llm (see ``app.core.llm``).

Every call names a ``feature``; lfd-llm records tokens and cost per call in
``lfd_llm_usage``, which the learnfromdata platform charts next to Railway.
"""
from __future__ import annotations

import logging
from typing import Any, Optional

from lfd_llm import Usage

from app.core.llm import SLOW_TIMEOUT_S, get_llm, get_slow_llm
from app.services.generation_models import writer

logger = logging.getLogger(__name__)

# Lemma JSON can include multiple scripts, IPA, long descriptions and examples;
# reasoning tokens count against this cap too, so keep it generous.
LEMMA_GENERATION_MAX_OUTPUT_TOKENS = 16384
# Card content (lemmas): reasoning tokens were most of
# the output bill at the default (medium); low keeps them small.
CARD_REASONING = "low"


def usage_dict(usage: Usage) -> dict[str, Any]:
    """The token usage shape Talivo's responses and cron reports use."""
    return {
        "prompt_tokens": usage.input_tokens,
        "output_tokens": usage.output_tokens,
        "total_tokens": usage.tokens,
        "cached_content_token_count": usage.cached_tokens,
        "cost_usd": usage.cost_usd,
        "model_name": usage.model,
    }


def add_usage(total: Optional[dict[str, Any]], usage: dict[str, Any]) -> dict[str, Any]:
    """Sum two usage dicts (from ``usage_dict``); ``llm_calls`` counts the calls."""
    out = dict(total or {"llm_calls": 0})
    for key in ("prompt_tokens", "output_tokens", "total_tokens", "cached_content_token_count", "cost_usd"):
        out[key] = (out.get(key) or 0) + (usage.get(key) or 0)
    out["llm_calls"] = int(out.get("llm_calls") or 0) + 1
    out.setdefault("model_name", usage.get("model_name"))
    return out


def call_llm_json(
    prompt: str,
    system_instruction: Optional[str] = None,
    *,
    feature: str,
    model: Optional[str] = None,
    max_output_tokens: Optional[int] = None,
    reasoning: Optional[str] = None,
    user_id: Any = None,
    log_context: Optional[str] = None,
    slow: bool = False,
    timeout_s: Optional[float] = None,
    once: bool = False,
) -> tuple[dict, dict]:
    """One JSON object from the model, and its token usage.

    The prompt should describe the JSON it wants. Invalid JSON is retried once
    (lfd-llm); after that ``lfd_llm.LLMError`` is raised. ``slow``: a very long answer, which
    may take up to 10 minutes (``get_slow_llm``); ``timeout_s``: as slow, with this time-out.
    ``once``: one request only, never resent (no retry on invalid JSON, a time-out or a server
    error): for an expensive call whose caller has its own fallback.
    """
    if log_context:
        logger.debug("llm %s (%s)", feature, log_context)
    if timeout_s is not None or once:
        client = get_slow_llm(timeout_s or SLOW_TIMEOUT_S, max_retries=0 if once else 1)
    else:
        client = get_slow_llm() if slow else get_llm()
    extra = {"attempts": 1} if once else {}
    result = client.json(
        prompt,
        feature=feature,
        system=system_instruction,
        model=model or writer(feature),
        user_id=user_id,
        max_output_tokens=max_output_tokens,
        reasoning=reasoning,
        **extra,
    )
    return result.value, usage_dict(result.usage)


def caption_image(
    context_prompt: str,
    image_bytes: bytes,
    *,
    user_id: Any = None,
) -> str:
    """One complete sentence of 8-12 words describing the image, in the asked language."""
    prompt = (
        context_prompt.strip()
        + " Important: Your reply must be exactly one complete natural sentence "
        "of 8 to 12 words. Do not truncate, abbreviate, or stop mid-sentence. "
        "Output can only be that single sentence, nothing else."
    ).strip()
    llm = get_llm()
    result = llm.text(
        llm.messages(prompt, images=[image_bytes]),
        feature="image_caption",
        user_id=user_id,
        max_output_tokens=2048,
        reasoning="low",
    )
    text = (result.value or "").strip()
    if not text:
        raise Exception("LLM returned empty caption")
    return text
