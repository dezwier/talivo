"""Gemini usage cost estimates from published Standard text rates."""
from app.services.llm_service import calculate_gemini_usage_cost_usd, redact_gemini_error_text


def test_cost_breakdown_sums_to_total_gemini_3_flash():
    total, bd = calculate_gemini_usage_cost_usd(
        prompt_tokens=6028,
        output_tokens=196,
        cached_content_tokens=4036,
        thoughts_tokens=3826,
        model_name="gemini-3-flash-preview",
    )
    parts = (
        float(bd["input_fresh_usd"])
        + float(bd["cache_read_usd"])
        + float(bd["output_visible_usd"])
        + float(bd["thoughts_usd"])
    )
    assert abs(parts - total) < 1e-12
    assert abs(float(bd["total_usd"]) - total) < 1e-12
    assert bd["usd_per_million"]["input"] == 0.50
    assert bd["usd_per_million"]["output"] == 3.00
    assert bd["usd_per_million"]["cache_read"] == 0.05


def test_thoughts_use_output_rate_not_input():
    _, bd = calculate_gemini_usage_cost_usd(
        prompt_tokens=1000,
        output_tokens=0,
        cached_content_tokens=0,
        thoughts_tokens=1000,
        model_name="gemini-3-flash-preview",
    )
    out_rate = bd["usd_per_million"]["output"]
    assert bd["thoughts_usd"] == 1000 / 1_000_000 * out_rate
    assert bd["output_visible_usd"] == 0.0


def test_redact_gemini_error_text_strips_api_key_query_param():
    raw = (
        "Gemini API request failed: 400 Client Error: Bad Request for url: "
        "https://generativelanguage.googleapis.com/v1beta/models/"
        "gemini-3-flash-preview:generateContent?key=AIzaSyEXAMPLEKEY"
    )
    redacted = redact_gemini_error_text(raw)
    assert "AIzaSyEXAMPLEKEY" not in redacted
    assert "key=[redacted]" in redacted
