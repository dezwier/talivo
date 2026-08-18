"""Gemini speech transcription prompt."""
from app.core.config import settings
from app.services import llm_service


class _FakeResponse:
    def __init__(self, payload: dict, status_code: int = 200):
        self._payload = payload
        self.status_code = status_code

    def json(self):
        return self._payload

    def raise_for_status(self):
        if self.status_code >= 400:
            raise Exception(f"status {self.status_code}")


def test_transcribe_prompt_asks_for_verbatim_disfluencies(monkeypatch):
    captured: dict = {}

    def _fake_post(url, json=None, headers=None, timeout=None):
        captured["json"] = json
        return _FakeResponse(
            {
                "candidates": [
                    {
                        "content": {
                            "parts": [{"text": "Um... I I went to the, to the shop."}]
                        }
                    }
                ]
            }
        )

    monkeypatch.setattr(settings, "google_gemini_api_key", "test-key")
    monkeypatch.setattr(llm_service.requests, "post", _fake_post)

    text = llm_service.transcribe_audio_with_gemini(
        b"fake-audio",
        mime_type="audio/mp4",
        language_name="English",
        model_name="gemini-test",
    )

    prompt = captured["json"]["contents"][0]["parts"][1]["text"]
    assert "verbatim" in prompt.lower()
    assert "fillers" in prompt.lower()
    assert "false starts" in prompt.lower()
    assert "do not clean up" in prompt.lower()
    assert text == "Um... I I went to the, to the shop."
