"""
LLM calls for Talivo: OpenAI through the shared lfd-llm (see ``app.core.llm``).

Every call names a ``feature``; lfd-llm records tokens and cost per call in
``lfd_llm_usage``, which the learnfromdata platform charts next to Railway.
"""
from __future__ import annotations

import logging
from typing import Any, Iterator, Optional

from lfd_llm import Usage

from app.core.llm import get_llm

logger = logging.getLogger(__name__)

# Lemma JSON can include multiple scripts, IPA, long descriptions and examples;
# reasoning tokens count against this cap too, so keep it generous.
LEMMA_GENERATION_MAX_OUTPUT_TOKENS = 16384
# Talks replies are short spoken turns; minimal reasoning keeps them fast.
CHAT_REASONING = "minimal"

_AUDIO_EXTENSIONS = {
    "audio/mp4": "m4a",
    "audio/m4a": "m4a",
    "audio/x-m4a": "m4a",
    "audio/aac": "m4a",
    "audio/mpeg": "mp3",
    "audio/mp3": "mp3",
    "audio/wav": "wav",
    "audio/x-wav": "wav",
    "audio/webm": "webm",
    "audio/ogg": "ogg",
}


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
) -> tuple[dict, dict]:
    """One JSON object from the model, and its token usage.

    The prompt should describe the JSON it wants. Invalid JSON is retried once
    (lfd-llm); after that ``lfd_llm.LLMError`` is raised.
    """
    if log_context:
        logger.debug("llm %s (%s)", feature, log_context)
    result = get_llm().json(
        prompt,
        feature=feature,
        system=system_instruction,
        model=model,
        user_id=user_id,
        max_output_tokens=max_output_tokens,
        reasoning=reasoning,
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


def _chat_messages(messages: list[dict[str, str]], system_instruction: str) -> list[dict[str, str]]:
    """Talivo history items are {role: user|assistant, text}; OpenAI wants {role, content}."""
    out = [{"role": "system", "content": system_instruction}]
    for item in messages:
        text = (item.get("text") or "").strip()
        if not text:
            continue
        role = "assistant" if (item.get("role") or "").strip().lower() == "assistant" else "user"
        out.append({"role": role, "content": text})
    if len(out) == 1:
        raise Exception("Chat requires at least one non-empty message")
    return out


def call_llm_chat(
    messages: list[dict[str, str]],
    system_instruction: str,
    *,
    max_output_tokens: int = 2048,
    user_id: Any = None,
) -> tuple[str, dict[str, Any]]:
    """Multi-turn chat reply (plain text) and its token usage."""
    result = get_llm().text(
        _chat_messages(messages, system_instruction),
        feature="conversation",
        user_id=user_id,
        max_output_tokens=max_output_tokens,
        reasoning=CHAT_REASONING,
    )
    text = (result.value or "").strip()
    if not text:
        raise Exception("LLM returned empty response")
    return text, usage_dict(result.usage)


def stream_llm_chat(
    messages: list[dict[str, str]],
    system_instruction: str,
    *,
    max_output_tokens: int = 2048,
    user_id: Any = None,
) -> Iterator[str]:
    """Text deltas of a multi-turn chat reply; usage is recorded when the stream ends."""
    return get_llm().stream(
        _chat_messages(messages, system_instruction),
        feature="conversation",
        user_id=user_id,
        max_output_tokens=max_output_tokens,
        reasoning=CHAT_REASONING,
    )


def transcribe_audio(
    audio_bytes: bytes,
    *,
    mime_type: str,
    language_name: str,
    user_id: Any = None,
) -> str:
    """Verbatim transcript, hesitations included. Empty when nothing was said."""
    if not audio_bytes:
        raise Exception("Audio is empty")
    extension = _AUDIO_EXTENSIONS.get((mime_type or "").split(";")[0].strip().lower(), "m4a")
    prompt = (
        f"Verbatim {language_name} speech by a language learner, exactly as spoken: "
        "um, uh, er... repetitions, false starts and mistakes are kept."
    )
    result = get_llm().transcribe(
        audio_bytes,
        feature="conversation_stt",
        filename=f"audio.{extension}",
        prompt=prompt,
        user_id=user_id,
    )
    return result.value
