"""
LLM service for API calls.
"""
import base64
import json
import logging
import re
import time
import requests
from typing import Any, Optional

from app.core.config import settings
from app.services.platform_config import get_gemini_model, get_gemini_temperature

logger = logging.getLogger(__name__)

# Paid tier, Standard, text (and text cache read) — snapshot from:
# https://ai.google.dev/gemini-api/docs/pricing
# Values are USD per 1,000,000 tokens. Output rate applies to both visible output and
# thinking/reasoning tokens ("Output price (including thinking tokens)" on that page).
_GEMINI_LONG_CONTEXT_THRESHOLD = 200_000
_GEMINI_API_KEY_IN_URL_RE = re.compile(r"([?&]key=)[^&\s]+", re.IGNORECASE)


def redact_gemini_error_text(text: str) -> str:
    """Strip Gemini API keys from request URLs before logging or raising."""
    return _GEMINI_API_KEY_IN_URL_RE.sub(r"\1[redacted]", text)


def _gemini_standard_text_rates_usd_per_million(
    model_name: str, context_token_estimate: int
) -> tuple[float, float, float, str]:
    """
    Returns (input_rate, output_rate, cache_read_rate, label).
    cache_read_rate is 0 when the published table has no context-caching row for that model.
    context_token_estimate: promptTokenCount + cachedContentTokenCount (approx. request context).
    """
    m = (model_name or get_gemini_model() or "").strip().lower()
    long_ctx = context_token_estimate > _GEMINI_LONG_CONTEXT_THRESHOLD

    if "2.5-flash-lite" in m or "flash-lite-preview-09" in m:
        return (0.10, 0.40, 0.01, "gemini-2.5-flash-lite standard text")
    if "2.5-flash" in m:
        return (0.30, 2.50, 0.03, "gemini-2.5-flash standard text")
    if "2.5-pro" in m:
        if long_ctx:
            return (2.50, 15.00, 0.25, "gemini-2.5-pro standard text (>200k context)")
        return (1.25, 10.00, 0.125, "gemini-2.5-pro standard text (<=200k context)")
    if "3.1-pro" in m:
        if long_ctx:
            return (4.00, 18.00, 0.40, "gemini-3.1-pro standard text (>200k context)")
        return (2.00, 12.00, 0.20, "gemini-3.1-pro standard text (<=200k context)")
    if "3.1-flash-lite" in m:
        return (0.25, 1.50, 0.025, "gemini-3.1-flash-lite standard text")
    if "3-flash-preview" in m or "3.1-flash" in m:
        return (0.50, 3.00, 0.05, "gemini-3-flash family standard text")
    if "2.0-flash-lite" in m:
        return (0.075, 0.30, 0.0, "gemini-2.0-flash-lite standard text (no cache row)")
    if "2.0-flash" in m:
        return (0.10, 0.40, 0.025, "gemini-2.0-flash standard text")
    if "pro" in m:
        if long_ctx:
            return (2.50, 15.00, 0.25, "fallback pro-tier standard text (>200k context)")
        return (1.25, 10.00, 0.125, "fallback pro-tier standard text (<=200k context)")
    if "flash" in m:
        return (0.50, 3.00, 0.05, "fallback flash-tier standard text")
    return (0.50, 3.00, 0.05, "default gemini-3-flash-preview standard text")


def calculate_gemini_usage_cost_usd(
    *,
    prompt_tokens: int,
    output_tokens: int,
    cached_content_tokens: int = 0,
    thoughts_tokens: int = 0,
    model_name: Optional[str] = None,
) -> tuple[float, dict[str, Any]]:
    """
    Estimate USD cost from usageMetadata-style counts.

    - Fresh prompt tokens (promptTokenCount when using implicit cache: non-cached portion) at input rate.
    - Cached prompt tokens (cachedContentTokenCount) at context cache *read* rate.
    - candidatesTokenCount at output rate.
    - thoughtsTokenCount at the same output rate (per Google pricing: output includes thinking).
    """
    pt = int(prompt_tokens or 0)
    ot = int(output_tokens or 0)
    ct = int(cached_content_tokens or 0)
    tt = int(thoughts_tokens or 0)
    ctx = pt + ct
    mid = (model_name or get_gemini_model()).strip()
    inp_r, out_r, cache_r, tier_label = _gemini_standard_text_rates_usd_per_million(mid, ctx)
    scale = 1.0 / 1_000_000
    usd_in = pt * scale * inp_r
    usd_cache = ct * scale * cache_r
    usd_out_vis = ot * scale * out_r
    usd_thoughts = tt * scale * out_r
    total = usd_in + usd_cache + usd_out_vis + usd_thoughts
    breakdown: dict[str, Any] = {
        "input_fresh_usd": usd_in,
        "cache_read_usd": usd_cache,
        "output_visible_usd": usd_out_vis,
        "thoughts_usd": usd_thoughts,
        "total_usd": total,
        "usd_per_million": {
            "input": inp_r,
            "output": out_r,
            "cache_read": cache_r,
        },
        "pricing_tier": tier_label,
        "pricing_reference": "https://ai.google.dev/gemini-api/docs/pricing",
    }
    return total, breakdown


def calculate_gemini_cost(prompt_tokens: int, output_tokens: int, model_name: Optional[str] = None) -> float:
    """Legacy: same as full usage with no cache hits and no thinking tokens."""
    total, _ = calculate_gemini_usage_cost_usd(
        prompt_tokens=prompt_tokens,
        output_tokens=output_tokens,
        cached_content_tokens=0,
        thoughts_tokens=0,
        model_name=model_name,
    )
    return total


GEMINI_REQUEST_TIMEOUT_SECONDS = 60
MAX_JSON_PARSE_ATTEMPTS = 3
MAX_TIMEOUT_RETRY_ATTEMPTS = 3

# Lemma JSON can include multiple scripts, IPA, long target-language descriptions, and
# example sentences; default 4096 is too small for some concepts (truncation → invalid JSON).
LEMMA_GENERATION_MAX_OUTPUT_TOKENS = 16384
# Lemma-only HTTP read timeout. Thinking-heavy completions (same model) can exceed the
# default GEMINI_REQUEST_TIMEOUT_SECONDS (e.g. polysemous English verbs → French).
LEMMA_GENERATION_HTTP_TIMEOUT_SECONDS = 120


def _normalize_cache_tokens_details(raw: Any) -> list[dict[str, Any]]:
    """Map Gemini usageMetadata.cacheTokensDetails to plain dicts (camelCase in, snake_case out)."""
    if not isinstance(raw, list):
        return []
    out: list[dict[str, Any]] = []
    for item in raw:
        if not isinstance(item, dict):
            continue
        out.append(
            {
                "modality": item.get("modality"),
                "token_count": int(item.get("tokenCount", 0) or 0),
            }
        )
    return out


def call_gemini_api(
    prompt: str,
    system_instruction: Optional[str] = None,
    *,
    model_name: Optional[str] = None,
    max_output_tokens: Optional[int] = None,
    response_mime_type_json: bool = False,
    temperature: Optional[float] = None,
    timeout_seconds: Optional[int] = None,
    log_context: Optional[str] = None,
    thinking_level: Optional[str] = None,
) -> tuple[dict, dict]:
    """
    Call Gemini API to generate concept and lemma data.
    On JSON parse failure, retries the full request up to MAX_JSON_PARSE_ATTEMPTS times.

    Args:
        prompt: The prompt to send to the LLM
        system_instruction: Optional system instruction to provide context (sent once, reused for multiple calls)
        model_name: If set, use this model id instead of Lemma model (platform config / settings)
        max_output_tokens: Base generation maxOutputTokens (default 4096). On JSON parse
            failure, retries double the cap (up to 65536) so truncated responses can recover.
        response_mime_type_json: If True, set responseMimeType to application/json (stricter JSON output)
        temperature: Override settings.gemini_temperature for this call
        timeout_seconds: HTTP timeout (default GEMINI_REQUEST_TIMEOUT_SECONDS)
        log_context: Optional short text appended to logs for traceability (e.g. concept/term/lang)
        thinking_level: Gemini 3+ only — e.g. "low", "minimal", "medium", "high". Passed as
            generationConfig.thinkingConfig.thinkingLevel to reduce reasoning token cost.

    Returns:
        Tuple of (parsed JSON response from the LLM, token usage dict with keys:
                  'prompt_tokens', 'output_tokens', 'total_tokens', 'cost_usd', 'model_name',
                  'cached_content_token_count' (implicit/explicit cache hits; 0 if absent),
                  'cache_tokens_details' (optional list of {modality, token_count}),
                  'thoughts_token_count' (thinking models; 0 if absent),
                  'cost_breakdown_usd' (dict from calculate_gemini_usage_cost_usd))

    Raises:
        Exception: If API call fails or response is invalid (including after retries)
    """
    api_key = settings.google_gemini_api_key
    if not api_key:
        raise Exception("Google Gemini API key not configured")

    resolved_model = model_name or get_gemini_model()
    base_url = f"https://generativelanguage.googleapis.com/v1beta/models/{resolved_model}:generateContent"

    base_for_cap = 4096 if max_output_tokens is None else int(max_output_tokens)
    temp = get_gemini_temperature() if temperature is None else float(temperature)
    generation_config: dict[str, Any] = {
        "temperature": temp,
        "topK": 40,
        "topP": 0.95,
        "maxOutputTokens": min(base_for_cap, 65536),
    }
    if response_mime_type_json:
        generation_config["responseMimeType"] = "application/json"
    if thinking_level:
        generation_config["thinkingConfig"] = {"thinkingLevel": str(thinking_level).strip().lower()}

    payload = {
        "contents": [{
            "parts": [{
                "text": prompt
            }]
        }],
        "generationConfig": generation_config,
    }

    if system_instruction:
        payload["systemInstruction"] = {
            "parts": [{
                "text": system_instruction
            }]
        }

    last_json_error: Optional[Exception] = None
    extracted_text: Optional[str] = None
    req_timeout = int(timeout_seconds) if timeout_seconds is not None else GEMINI_REQUEST_TIMEOUT_SECONDS
    for attempt in range(1, MAX_JSON_PARSE_ATTEMPTS + 1):
        timeout_tries = 0
        try:
            while True:
                # Escalate on each attempt so truncated JSON (MAX_TOKENS) can succeed on retry.
                mult = 2 ** (attempt - 1)
                payload["generationConfig"]["maxOutputTokens"] = min(base_for_cap * mult, 65536)
                extracted_text = None
                try:
                    response = requests.post(
                        f"{base_url}?key={api_key}",
                        json=payload,
                        headers={"Content-Type": "application/json"},
                        timeout=req_timeout,
                    )
                    break
                except requests.exceptions.Timeout:
                    timeout_tries += 1
                    if timeout_tries >= MAX_TIMEOUT_RETRY_ATTEMPTS:
                        logger.error(
                            "Gemini did not respond within %s seconds after %s attempts%s",
                            req_timeout,
                            timeout_tries,
                            f" ({log_context})" if log_context else "",
                        )
                        raise Exception(
                            f"Gemini did not respond within {req_timeout} seconds"
                        ) from None
                    logger.warning(
                        "Gemini timeout (%s/%s) after %ss; retrying request%s",
                        timeout_tries,
                        MAX_TIMEOUT_RETRY_ATTEMPTS,
                        req_timeout,
                        f" ({log_context})" if log_context else "",
                    )
                    time.sleep(0.7 * timeout_tries)
            response.raise_for_status()
            data = response.json()

            usage_metadata = data.get('usageMetadata', {})
            prompt_tokens = usage_metadata.get('promptTokenCount', 0)
            output_tokens = usage_metadata.get('candidatesTokenCount', 0)
            thoughts_tokens = int(usage_metadata.get('thoughtsTokenCount', 0) or 0)
            total_tokens = usage_metadata.get('totalTokenCount', prompt_tokens + output_tokens)
            cached_content_tokens = int(usage_metadata.get('cachedContentTokenCount', 0) or 0)
            cache_details = _normalize_cache_tokens_details(usage_metadata.get('cacheTokensDetails'))
            cost_usd, cost_breakdown = calculate_gemini_usage_cost_usd(
                prompt_tokens=int(prompt_tokens or 0),
                output_tokens=int(output_tokens or 0),
                cached_content_tokens=cached_content_tokens,
                thoughts_tokens=thoughts_tokens,
                model_name=resolved_model,
            )
            token_usage = {
                'prompt_tokens': prompt_tokens,
                'output_tokens': output_tokens,
                'thoughts_token_count': thoughts_tokens,
                'total_tokens': total_tokens,
                'cost_usd': cost_usd,
                'cost_breakdown_usd': cost_breakdown,
                'model_name': resolved_model,
                'cached_content_token_count': cached_content_tokens,
                'cache_tokens_details': cache_details,
            }

            if 'candidates' not in data or len(data['candidates']) == 0:
                raise Exception("LLM response missing candidates")

            candidate = data['candidates'][0]
            finish_reason = candidate.get("finishReason")
            if finish_reason == "MAX_TOKENS":
                logger.warning(
                    "Gemini hit output token limit (finishReason=MAX_TOKENS); "
                    "response may be truncated — consider raising max_output_tokens for this caller",
                )
            if 'content' not in candidate or 'parts' not in candidate['content']:
                raise Exception("LLM response missing content or parts")

            extracted_text = candidate['content']['parts'][0].get('text', '').strip()
            if not extracted_text:
                raise Exception("LLM returned empty response")

            extracted_text = extracted_text.strip()
            if extracted_text.startswith('```'):
                lines = extracted_text.split('\n')
                extracted_text = '\n'.join(lines[1:-1]) if lines[0].startswith('```') else extracted_text
                if extracted_text.endswith('```'):
                    extracted_text = extracted_text[:-3]

            llm_data = json.loads(extracted_text)
            return llm_data, token_usage

        except json.JSONDecodeError as e:
            last_json_error = e
            logger.error(
                "Failed to parse LLM JSON response (attempt %d/%d): %s",
                attempt, MAX_JSON_PARSE_ATTEMPTS, e,
            )
            snippet = (extracted_text or "(not available)")[:500]
            logger.error("Response text (first 500 chars): %s", snippet)
            if attempt >= 2:
                logger.warning(
                    "Retrying Gemini call after JSON parse failure (attempt %d of %d)",
                    attempt, MAX_JSON_PARSE_ATTEMPTS,
                )
            if attempt < MAX_JSON_PARSE_ATTEMPTS:
                time.sleep(min(3.0, 0.6 * attempt))
            if attempt == MAX_JSON_PARSE_ATTEMPTS:
                raise Exception("LLM returned invalid JSON after 3 attempts") from last_json_error
        except requests.exceptions.RequestException as e:
            error_msg = f"Gemini API request failed: {str(e)}"
            if hasattr(e, 'response') and e.response is not None:
                try:
                    error_data = e.response.json()
                    error_msg += f" - {error_data}"
                except Exception:
                    error_msg += f" - Status: {e.response.status_code}"
            error_msg = redact_gemini_error_text(error_msg)
            logger.error(error_msg)
            raise Exception(error_msg) from e

    raise Exception("LLM returned invalid JSON after 3 attempts") from last_json_error


def call_gemini_image_caption(
    context_prompt: str,
    image_bytes: bytes,
    mime_type: str = "image/jpeg",
) -> str:
    """
    Call Gemini API with one image and a text context prompt; return generated caption text.

    Args:
        context_prompt: Instruction and context (e.g. language, topic descriptions, 8-12 word rule).
        image_bytes: Raw image bytes.
        mime_type: MIME type of the image (e.g. image/jpeg, image/png, image/webp).

    Returns:
        Generated caption string (stripped). Never truncated; must be one full sentence of 8-12 words.

    Raises:
        Exception: If API key missing, request fails, or response has no text.
    """
    api_key = settings.google_gemini_api_key
    if not api_key:
        raise Exception("Google Gemini API key not configured")

    model_name = get_gemini_model()
    base_url = f"https://generativelanguage.googleapis.com/v1beta/models/{model_name}:generateContent"

    image_b64 = base64.standard_b64encode(image_bytes).decode("ascii")

    # Enforce one complete natural sentence of 8-12 words; no truncation.
    server_instruction = (
        " Important: Your reply must be exactly one complete natural sentence "
        "of 8 to 12 words. Do not truncate, abbreviate, or stop mid-sentence. "
        "Output can only be that single sentence, nothing else."
    )
    full_prompt = (context_prompt.strip() + server_instruction).strip()

    payload = {
        "contents": [
            {
                "parts": [
                    {
                        "inlineData": {
                            "mimeType": mime_type,
                            "data": image_b64,
                        }
                    },
                    {"text": full_prompt},
                ]
            }
        ],
        "generationConfig": {
            "temperature": get_gemini_temperature(),
            "topK": 40,
            "topP": 0.95,
            "maxOutputTokens": 512,
        },
    }

    response = requests.post(
        f"{base_url}?key={api_key}",
        json=payload,
        headers={"Content-Type": "application/json"},
        timeout=GEMINI_REQUEST_TIMEOUT_SECONDS,
    )
    response.raise_for_status()
    data = response.json()

    if "candidates" not in data or len(data["candidates"]) == 0:
        raise Exception("LLM response missing candidates")

    candidate = data["candidates"][0]
    if "content" not in candidate or "parts" not in candidate["content"]:
        raise Exception("LLM response missing content or parts")

    text = candidate["content"]["parts"][0].get("text", "").strip()
    if not text:
        raise Exception("LLM returned empty caption")

    return text


def _gemini_speed_thinking_config(model_name: str) -> Optional[dict[str, Any]]:
    """Thinking config that minimizes time-to-first-token for Talks STT/LLM.

    Gemini 2.5 can disable thinking (`thinkingBudget: 0`). Gemini 3.x cannot;
    `minimal` is the fastest allowed level.
    """
    resolved = (model_name or "").strip().lower()
    if "2.5" in resolved:
        return {"thinkingBudget": 0}
    if "gemini-3" in resolved or "3.1-flash" in resolved or "3-flash" in resolved:
        return {"thinkingLevel": "minimal"}
    return None


def _apply_speed_thinking(generation_config: dict[str, Any], model_name: str) -> None:
    thinking = _gemini_speed_thinking_config(model_name)
    if thinking:
        generation_config["thinkingConfig"] = thinking


def _gemini_chat_contents(messages: list[dict[str, str]]) -> list[dict[str, Any]]:
    contents: list[dict[str, Any]] = []
    for item in messages:
        role = (item.get("role") or "").strip().lower()
        text = (item.get("text") or "").strip()
        if not text:
            continue
        gemini_role = "model" if role == "assistant" else "user"
        contents.append({"role": gemini_role, "parts": [{"text": text}]})
    return contents


def _extract_gemini_stream_text(data: dict[str, Any]) -> str:
    """Visible text in a streamGenerateContent SSE payload. Empty if none yet."""
    candidates = data.get("candidates") or []
    if not candidates:
        return ""
    parts = ((candidates[0] or {}).get("content") or {}).get("parts") or []
    chunks: list[str] = []
    for part in parts:
        if not isinstance(part, dict) or part.get("thought"):
            continue
        text = part.get("text") or ""
        if text:
            chunks.append(text)
    return "".join(chunks)


def _extract_gemini_candidate_text(data: dict[str, Any]) -> str:
    if "candidates" not in data or len(data["candidates"]) == 0:
        raise Exception("LLM response missing candidates")
    candidate = data["candidates"][0]
    finish_reason = candidate.get("finishReason")
    if finish_reason == "MAX_TOKENS":
        logger.warning(
            "Gemini hit output token limit (finishReason=MAX_TOKENS); "
            "visible text may be truncated"
        )
    if "content" not in candidate or "parts" not in candidate["content"]:
        raise Exception("LLM response missing content or parts")
    chunks: list[str] = []
    for part in candidate["content"]["parts"] or []:
        if not isinstance(part, dict) or part.get("thought"):
            continue
        text = (part.get("text") or "").strip()
        if text:
            chunks.append(text)
    text = "\n".join(chunks).strip()
    if not text:
        raise Exception("LLM returned empty response")
    return text


def _gemini_token_usage(data: dict[str, Any], model_name: str) -> dict[str, Any]:
    usage_metadata = data.get("usageMetadata", {}) or {}
    prompt_tokens = usage_metadata.get("promptTokenCount", 0)
    output_tokens = usage_metadata.get("candidatesTokenCount", 0)
    thoughts_tokens = int(usage_metadata.get("thoughtsTokenCount", 0) or 0)
    total_tokens = usage_metadata.get("totalTokenCount", prompt_tokens + output_tokens)
    cached_content_tokens = int(usage_metadata.get("cachedContentTokenCount", 0) or 0)
    cost_usd, cost_breakdown = calculate_gemini_usage_cost_usd(
        prompt_tokens=int(prompt_tokens or 0),
        output_tokens=int(output_tokens or 0),
        cached_content_tokens=cached_content_tokens,
        thoughts_tokens=thoughts_tokens,
        model_name=model_name,
    )
    return {
        "prompt_tokens": prompt_tokens,
        "output_tokens": output_tokens,
        "thoughts_token_count": thoughts_tokens,
        "total_tokens": total_tokens,
        "cost_usd": cost_usd,
        "cost_breakdown_usd": cost_breakdown,
        "model_name": model_name,
        "cached_content_token_count": cached_content_tokens,
    }


def _gemini_chat_payload(
    messages: list[dict[str, str]],
    system_instruction: str,
    *,
    model_name: str,
    temperature: float,
    max_output_tokens: int,
) -> dict[str, Any]:
    contents = _gemini_chat_contents(messages)
    if not contents:
        raise Exception("Gemini chat requires at least one non-empty message")
    generation_config: dict[str, Any] = {
        "temperature": temperature,
        "topK": 40,
        "topP": 0.95,
        "maxOutputTokens": min(int(max_output_tokens), 65536),
    }
    _apply_speed_thinking(generation_config, model_name)
    return {
        "contents": contents,
        "generationConfig": generation_config,
        "systemInstruction": {"parts": [{"text": system_instruction}]},
    }


def call_gemini_chat(
    messages: list[dict[str, str]],
    system_instruction: str,
    *,
    model_name: Optional[str] = None,
    temperature: Optional[float] = None,
    max_output_tokens: int = 512,
    timeout_seconds: Optional[int] = None,
) -> tuple[str, dict[str, Any]]:
    """Multi-turn chat. `messages` items are {role: user|assistant, text: str}.

    Returns (plain assistant text, token usage dict). Does not JSON-parse.
    Talks uses a small maxOutputTokens cap and does not retry MAX_TOKENS —
    replies are short spoken turns, and a retry would double latency.
    """
    api_key = settings.google_gemini_api_key
    if not api_key:
        raise Exception("Google Gemini API key not configured")
    if not messages:
        raise Exception("Gemini chat requires at least one message")

    resolved_model = model_name or get_gemini_model()
    base_url = (
        f"https://generativelanguage.googleapis.com/v1beta/models/"
        f"{resolved_model}:generateContent"
    )
    temp = get_gemini_temperature() if temperature is None else float(temperature)
    payload = _gemini_chat_payload(
        messages,
        system_instruction,
        model_name=resolved_model,
        temperature=temp,
        max_output_tokens=max_output_tokens,
    )
    req_timeout = (
        int(timeout_seconds) if timeout_seconds is not None else GEMINI_REQUEST_TIMEOUT_SECONDS
    )
    response = requests.post(
        f"{base_url}?key={api_key}",
        json=payload,
        headers={"Content-Type": "application/json"},
        timeout=req_timeout,
    )
    try:
        response.raise_for_status()
    except requests.exceptions.RequestException as e:
        error_msg = redact_gemini_error_text(f"Gemini API request failed: {e}")
        logger.error(error_msg)
        raise Exception(error_msg) from e
    data = response.json()
    text = _extract_gemini_candidate_text(data)
    return text, _gemini_token_usage(data, resolved_model)


def stream_gemini_chat(
    messages: list[dict[str, str]],
    system_instruction: str,
    *,
    model_name: Optional[str] = None,
    temperature: Optional[float] = None,
    max_output_tokens: int = 512,
    timeout_seconds: Optional[int] = None,
):
    """Yield visible text deltas from `streamGenerateContent` (SSE)."""
    api_key = settings.google_gemini_api_key
    if not api_key:
        raise Exception("Google Gemini API key not configured")
    if not messages:
        raise Exception("Gemini chat requires at least one message")

    resolved_model = model_name or get_gemini_model()
    base_url = (
        f"https://generativelanguage.googleapis.com/v1beta/models/"
        f"{resolved_model}:streamGenerateContent"
    )
    temp = get_gemini_temperature() if temperature is None else float(temperature)
    payload = _gemini_chat_payload(
        messages,
        system_instruction,
        model_name=resolved_model,
        temperature=temp,
        max_output_tokens=max_output_tokens,
    )
    req_timeout = (
        int(timeout_seconds) if timeout_seconds is not None else GEMINI_REQUEST_TIMEOUT_SECONDS
    )
    response = requests.post(
        f"{base_url}?alt=sse&key={api_key}",
        json=payload,
        headers={"Content-Type": "application/json"},
        timeout=req_timeout,
        stream=True,
    )
    try:
        response.raise_for_status()
    except requests.exceptions.RequestException as e:
        error_msg = redact_gemini_error_text(f"Gemini API request failed: {e}")
        logger.error(error_msg)
        raise Exception(error_msg) from e
    for raw_line in response.iter_lines(decode_unicode=True):
        if not raw_line:
            continue
        line = raw_line.strip()
        if line.startswith("data:"):
            line = line[5:].strip()
        if not line or line == "[DONE]":
            continue
        try:
            data = json.loads(line)
        except json.JSONDecodeError:
            continue
        text = _extract_gemini_stream_text(data)
        if text:
            yield text


def transcribe_audio_with_gemini(
    audio_bytes: bytes,
    *,
    mime_type: str,
    language_name: str,
    model_name: Optional[str] = None,
) -> str:
    """Transcribe spoken audio verbatim, including hesitations. Returns plain text."""
    api_key = settings.google_gemini_api_key
    if not api_key:
        raise Exception("Google Gemini API key not configured")
    if not audio_bytes:
        raise Exception("Audio is empty")

    resolved_model = model_name or get_gemini_model()
    base_url = (
        f"https://generativelanguage.googleapis.com/v1beta/models/"
        f"{resolved_model}:generateContent"
    )
    audio_b64 = base64.standard_b64encode(audio_bytes).decode("ascii")
    prompt = (
        f"Transcribe this speech into {language_name} verbatim, exactly as spoken. "
        "Keep fillers (um, uh, er), repetitions, false starts, self-corrections, "
        "and mis-said or incomplete words. Mark a clear hesitation or pause with '...'. "
        "Do not clean up, paraphrase, or correct grammar, vocabulary, or pronunciation. "
        "Return only the transcript, with no quotes, labels, or commentary. "
        "If there are no spoken words — silence, noise, a tap, or a click — "
        "return an empty string. Do not invent, guess, or fill in common words "
        "such as greetings or thank-you words. "
        "If someone did speak, even quietly, unclearly, or with an accent, "
        "transcribe that speech verbatim."
    )
    payload = {
        "contents": [
            {
                "parts": [
                    {
                        "inlineData": {
                            "mimeType": mime_type or "audio/mp4",
                            "data": audio_b64,
                        }
                    },
                    {"text": prompt},
                ]
            }
        ],
        "generationConfig": {
            "temperature": 0.0,
            "maxOutputTokens": 1024,
        },
    }
    _apply_speed_thinking(payload["generationConfig"], resolved_model)
    response = requests.post(
        f"{base_url}?key={api_key}",
        json=payload,
        headers={"Content-Type": "application/json"},
        timeout=GEMINI_REQUEST_TIMEOUT_SECONDS,
    )
    try:
        response.raise_for_status()
    except requests.exceptions.RequestException as e:
        error_msg = redact_gemini_error_text(f"Gemini transcription failed: {e}")
        logger.error(error_msg)
        raise Exception(error_msg) from e
    data = response.json()
    try:
        return _extract_gemini_candidate_text(data)
    except Exception:
        return ""

