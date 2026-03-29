"""
LLM service for API calls.
"""
import base64
import requests
import json
import logging
from typing import Optional
from app.core.config import settings

logger = logging.getLogger(__name__)


def calculate_gemini_cost(prompt_tokens: int, output_tokens: int, model_name: Optional[str] = None) -> float:
    """
    Calculate cost for Gemini API call based on token usage.
    
    Pricing (as of 2024):
    - gemini-2.5-flash: $0.075 per 1M input tokens, $0.30 per 1M output tokens
    - gemini-2.5-pro: $0.125 per 1M input tokens, $0.50 per 1M output tokens
    
    Args:
        prompt_tokens: Number of input tokens
        output_tokens: Number of output tokens
        model_name: Name of the model used
        
    Returns:
        Cost in USD
    """
    model = model_name or settings.gemini_model
    # Pricing per million tokens
    if "flash" in model.lower():
        input_price_per_million = 0.5
        output_price_per_million = 30
    elif "pro" in model.lower():
        input_price_per_million = 2
        output_price_per_million = 12
    else:
        # Default to flash pricing
        input_price_per_million = 0.075
        output_price_per_million = 0.30
    
    input_cost = (prompt_tokens / 1_000_000) * input_price_per_million
    output_cost = (output_tokens / 1_000_000) * output_price_per_million
    
    return input_cost + output_cost


GEMINI_REQUEST_TIMEOUT_SECONDS = 60
MAX_JSON_PARSE_ATTEMPTS = 3


def call_gemini_api(
    prompt: str,
    system_instruction: Optional[str] = None,
    *,
    model_name: Optional[str] = None,
) -> tuple[dict, dict]:
    """
    Call Gemini API to generate concept and lemma data.
    On JSON parse failure, retries the full request up to MAX_JSON_PARSE_ATTEMPTS times.

    Args:
        prompt: The prompt to send to the LLM
        system_instruction: Optional system instruction to provide context (sent once, reused for multiple calls)
        model_name: If set, use this Gemini model id instead of settings.gemini_model

    Returns:
        Tuple of (parsed JSON response from the LLM, token usage dict with keys:
                  'prompt_tokens', 'output_tokens', 'total_tokens', 'cost_usd', 'model_name')

    Raises:
        Exception: If API call fails or response is invalid (including after retries)
    """
    api_key = settings.google_gemini_api_key
    if not api_key:
        raise Exception("Google Gemini API key not configured")

    resolved_model = model_name or settings.gemini_model
    base_url = f"https://generativelanguage.googleapis.com/v1beta/models/{resolved_model}:generateContent"

    payload = {
        "contents": [{
            "parts": [{
                "text": prompt
            }]
        }],
        "generationConfig": {
            "temperature": settings.gemini_temperature,
            "topK": 40,
            "topP": 0.95,
            "maxOutputTokens": 4096,
        }
    }

    if system_instruction:
        payload["systemInstruction"] = {
            "parts": [{
                "text": system_instruction
            }]
        }

    last_json_error: Optional[Exception] = None
    extracted_text: Optional[str] = None
    for attempt in range(1, MAX_JSON_PARSE_ATTEMPTS + 1):
        try:
            extracted_text = None
            response = requests.post(
                f"{base_url}?key={api_key}",
                json=payload,
                headers={"Content-Type": "application/json"},
                timeout=GEMINI_REQUEST_TIMEOUT_SECONDS,
            )
            response.raise_for_status()
            data = response.json()

            usage_metadata = data.get('usageMetadata', {})
            prompt_tokens = usage_metadata.get('promptTokenCount', 0)
            output_tokens = usage_metadata.get('candidatesTokenCount', 0)
            total_tokens = usage_metadata.get('totalTokenCount', prompt_tokens + output_tokens)
            cost_usd = calculate_gemini_cost(prompt_tokens, output_tokens, resolved_model)
            token_usage = {
                'prompt_tokens': prompt_tokens,
                'output_tokens': output_tokens,
                'total_tokens': total_tokens,
                'cost_usd': cost_usd,
                'model_name': resolved_model,
            }

            if 'candidates' not in data or len(data['candidates']) == 0:
                raise Exception("LLM response missing candidates")

            candidate = data['candidates'][0]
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

        except requests.exceptions.Timeout:
            logger.error("Gemini did not respond within %s seconds", GEMINI_REQUEST_TIMEOUT_SECONDS)
            raise Exception(
                f"Gemini did not respond within {GEMINI_REQUEST_TIMEOUT_SECONDS} seconds"
            ) from None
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

    model_name = settings.gemini_model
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
            "temperature": settings.gemini_temperature,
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

