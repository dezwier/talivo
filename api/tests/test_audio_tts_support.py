"""TTS language support helpers."""
import pytest

from app.core.exceptions import ValidationError
from app.services.audio_service import (
    get_language_code_for_tts,
    get_voice_name_for_language,
    language_has_tts_support,
)


def test_language_has_tts_support_true_for_english():
    assert language_has_tts_support("en") is True


def test_languages_google_has_no_voice_for_have_no_tts():
    """Google has no Burmese or Maori voice: a voice name would fail with 400 does not exist."""
    assert language_has_tts_support("my") is False
    assert language_has_tts_support("mi") is False
    assert language_has_tts_support("lt") is True


def test_language_has_tts_support_false_without_fallback():
    for code in ("eo", "ev", "wu", "ia", "la", "sa", "ag", "on", "dt", "hv", "pi", "oe", "wy", "bh", "cu", "xx"):
        assert language_has_tts_support(code) is False


def test_get_language_code_for_tts_raises_when_unsupported():
    with pytest.raises(ValidationError, match="not supported"):
        get_language_code_for_tts("eo")


def test_get_voice_name_for_language_raises_when_unsupported():
    with pytest.raises(ValidationError, match="not supported"):
        get_voice_name_for_language("la")
