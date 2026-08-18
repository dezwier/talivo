"""Unit tests for concept image prompts."""

from app.services.image_service_prompting import (
    _IMAGE_SOURCE_DELIM,
    build_image_dynamic_user_suffix,
    build_image_prompt,
    build_image_static_user_prefix,
)


def test_image_prompt_static_before_dynamic():
    static = build_image_static_user_prefix()
    prompt = build_image_prompt(
        term="bank",
        description="financial institution",
        topic_description="Money and finance",
    )
    delim_idx = prompt.index(_IMAGE_SOURCE_DELIM)
    assert prompt[:delim_idx] == static
    dynamic = prompt[delim_idx + len(_IMAGE_SOURCE_DELIM) :]
    assert "bank" in dynamic
    assert "financial institution" in dynamic
    assert "Money and finance" in dynamic
    assert dynamic.strip().endswith("Term or phrase: bank")
    assert "NO TEXT" in static
    assert "NO BORDER" in static
    assert "NO WHITE BORDER" in static
    assert "NO BLACK BORDER" in static
    assert "bank" not in static


def test_image_dynamic_suffix_order():
    suffix = build_image_dynamic_user_suffix(
        "cat",
        description="small animal",
        topic_description="Pets",
    )
    assert suffix.index("Pets") < suffix.index("small animal")
    assert suffix.index("small animal") < suffix.index("Term or phrase: cat")
