"""A voice name Google does not have falls back to the language's default voice."""

from types import SimpleNamespace

from app.services import audio_service


class _Client:
    def __init__(self):
        self.voices = []

    def synthesize_speech(self, *, input, voice, audio_config):  # noqa: A002 - Google's keyword
        self.voices.append(voice.name)
        if voice.name:
            raise RuntimeError(f"400 Voice '{voice.name}' does not exist. Is it misspelled?")
        return SimpleNamespace(audio_content=b"mp3")


def test_an_unknown_voice_falls_back_to_the_language_default(monkeypatch):
    client = _Client()
    monkeypatch.setattr(audio_service, "_get_tts_client", lambda: client)
    monkeypatch.setitem(audio_service.TTS_VOICE_BY_LANGUAGE, "lt", "lt-LT-Gone-A")
    assert audio_service.generate_audio_with_google_tts("labas", "lt") == b"mp3"
    assert client.voices == ["lt-LT-Gone-A", ""]
