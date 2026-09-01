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
        model_name="gemini-2.5-flash-lite",
    )

    prompt = captured["json"]["contents"][0]["parts"][1]["text"]
    assert "verbatim" in prompt.lower()
    assert "fillers" in prompt.lower()
    assert "false starts" in prompt.lower()
    assert "do not clean up" in prompt.lower()
    assert "no spoken words" in prompt.lower()
    assert "do not invent" in prompt.lower()
    assert "do not return empty" not in prompt.lower()
    assert captured["json"]["generationConfig"]["thinkingConfig"]["thinkingBudget"] == 0
    assert text == "Um... I I went to the, to the shop."


def test_extract_skips_thought_parts_and_joins_visible_text():
    text = llm_service._extract_gemini_candidate_text(
        {
            "candidates": [
                {
                    "finishReason": "STOP",
                    "content": {
                        "parts": [
                            {"thought": True, "text": "I will invent a topic about"},
                            {"text": "A bakery on the corner just put out warm bread."},
                            {"text": "Would you like a loaf or a pastry?"},
                        ]
                    },
                }
            ]
        }
    )
    assert "invent a topic" not in text
    assert "warm bread" in text
    assert "loaf or a pastry" in text


def test_call_gemini_chat_uses_flash_lite_speed_thinking(monkeypatch):
    captured: dict = {}

    def _fake_post(url, json=None, headers=None, timeout=None):
        captured["json"] = json
        captured["url"] = url
        return _FakeResponse(
            {
                "candidates": [
                    {
                        "finishReason": "STOP",
                        "content": {"parts": [{"text": "Shall we walk to the market?"}]},
                    }
                ]
            }
        )

    monkeypatch.setattr(settings, "google_gemini_api_key", "test-key")
    monkeypatch.setattr(llm_service.requests, "post", _fake_post)
    monkeypatch.setattr(llm_service, "get_gemini_model", lambda: "gemini-2.5-flash-lite")
    monkeypatch.setattr(llm_service, "get_gemini_temperature", lambda: 0.8)

    text, _ = llm_service.call_gemini_chat(
        [{"role": "user", "text": "Open the conversation now."}],
        "You are a partner.",
        model_name="gemini-2.5-flash-lite",
    )

    config = captured["json"]["generationConfig"]
    assert config["maxOutputTokens"] == 512
    assert config["thinkingConfig"]["thinkingBudget"] == 0
    assert text == "Shall we walk to the market?"


def test_call_gemini_chat_does_not_retry_max_tokens(monkeypatch):
    attempts: list[int] = []

    def _fake_post(url, json=None, headers=None, timeout=None):
        cap = json["generationConfig"]["maxOutputTokens"]
        attempts.append(cap)
        return _FakeResponse(
            {
                "candidates": [
                    {
                        "finishReason": "MAX_TOKENS",
                        "content": {"parts": [{"text": "A baker just—"}]},
                    }
                ]
            }
        )

    monkeypatch.setattr(settings, "google_gemini_api_key", "test-key")
    monkeypatch.setattr(llm_service.requests, "post", _fake_post)
    monkeypatch.setattr(llm_service, "get_gemini_temperature", lambda: 0.8)

    text, _ = llm_service.call_gemini_chat(
        [{"role": "user", "text": "Open now."}],
        "You are a partner.",
        model_name="gemini-2.5-flash-lite",
        max_output_tokens=512,
    )

    assert attempts == [512]
    assert text == "A baker just—"


def test_gemini3_chat_uses_minimal_thinking(monkeypatch):
    captured: dict = {}

    def _fake_post(url, json=None, headers=None, timeout=None):
        captured["json"] = json
        return _FakeResponse(
            {
                "candidates": [
                    {
                        "finishReason": "STOP",
                        "content": {"parts": [{"text": "Hi there."}]},
                    }
                ]
            }
        )

    monkeypatch.setattr(settings, "google_gemini_api_key", "test-key")
    monkeypatch.setattr(llm_service.requests, "post", _fake_post)

    llm_service.call_gemini_chat(
        [{"role": "user", "text": "Hello."}],
        "You are a partner.",
        model_name="gemini-3-flash-preview",
    )
    assert captured["json"]["generationConfig"]["thinkingConfig"]["thinkingLevel"] == "minimal"
