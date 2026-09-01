"""Gemini Live Talks fast-path helpers."""
from app.services.conversation_service.live import (
    language_has_live_support,
    pcm16le_to_wav,
    try_live_voice_turn,
)


def test_live_language_gate():
    assert language_has_live_support("en")
    assert language_has_live_support("ja")
    assert not language_has_live_support("sw")


def test_pcm_wav_header_roundtrip():
    pcm = b"\x00\x01" * 8
    wav = pcm16le_to_wav(pcm, sample_rate=24000)
    assert wav.startswith(b"RIFF")
    assert b"WAVE" in wav[:12]
    assert wav.endswith(pcm)


def test_live_skips_unsupported_language():
    result = try_live_voice_turn(
        audio_bytes=b"x" * 2048,
        mime_type="audio/mp4",
        system_instruction="Be brief.",
        history=[],
        language_code="sw",
    )
    assert result is None
