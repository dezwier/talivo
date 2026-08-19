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
    assert "no speech at all" in prompt.lower()
    assert "unintelligible" not in prompt.lower()
    assert "do not return empty" in prompt.lower()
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


def test_call_gemini_chat_leaves_room_for_a_full_reply(monkeypatch):
    captured: dict = {}

    def _fake_post(url, json=None, headers=None, timeout=None):
        captured["json"] = json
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
    monkeypatch.setattr(llm_service, "get_gemini_model", lambda: "gemini-3-flash-preview")
    monkeypatch.setattr(llm_service, "get_gemini_temperature", lambda: 0.8)

    text, _ = llm_service.call_gemini_chat(
        [{"role": "user", "text": "Open the conversation now."}],
        "You are a partner.",
        model_name="gemini-3-flash-preview",
    )

    config = captured["json"]["generationConfig"]
    assert config["maxOutputTokens"] >= 2048
    assert config["thinkingConfig"]["thinkingLevel"] == "low"
    assert text == "Shall we walk to the market?"


def test_call_gemini_chat_retries_when_thinking_eats_the_token_cap(monkeypatch):
    attempts: list[int] = []

    def _fake_post(url, json=None, headers=None, timeout=None):
        cap = json["generationConfig"]["maxOutputTokens"]
        attempts.append(cap)
        truncated = cap < 4096
        return _FakeResponse(
            {
                "candidates": [
                    {
                        "finishReason": "MAX_TOKENS" if truncated else "STOP",
                        "content": {
                            "parts": [
                                {
                                    "text": (
                                        "A baker just—"
                                        if truncated
                                        else "A baker just opened. Want to go in?"
                                    )
                                }
                            ]
                        },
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
        model_name="gemini-3-flash-preview",
        max_output_tokens=2048,
    )

    assert attempts == [2048, 4096]
    assert text == "A baker just opened. Want to go in?"
