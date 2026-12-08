"""Talivo's LLM adapter over lfd-llm (OpenAI), with a fake OpenAI client."""
import base64
import io
from types import SimpleNamespace as NS

import pytest
from lfd_llm import LLM, UsageStore
from PIL import Image as PILImage
from sqlalchemy import create_engine
from sqlalchemy.pool import StaticPool

from app.services import llm_service
from app.services.image_service import service as image_service


def _png() -> bytes:
    buf = io.BytesIO()
    PILImage.new("RGB", (8, 8), color=(10, 20, 30)).save(buf, format="PNG")
    return buf.getvalue()


def _chat(text: str):
    return NS(
        choices=[NS(message=NS(content=text))],
        usage=NS(prompt_tokens=100, completion_tokens=20, prompt_tokens_details=NS(cached_tokens=40)),
    )


class FakeOpenAI:
    def __init__(self, replies=()):
        self.replies = list(replies)
        self.calls = []
        self.chat = NS(completions=NS(create=self._chat))
        self.images = NS(generate=self._image)
        self.audio = NS(transcriptions=NS(create=self._transcribe))

    def _chat(self, **kwargs):
        self.calls.append(kwargs)
        if kwargs.get("stream"):
            return iter([
                NS(choices=[NS(delta=NS(content="Ciao! "))], usage=None),
                NS(choices=[NS(delta=NS(content="Come stai?"))], usage=None),
                NS(choices=[], usage=NS(prompt_tokens=10, completion_tokens=4, prompt_tokens_details=None)),
            ])
        return self.replies.pop(0)

    def _image(self, **kwargs):
        self.calls.append(kwargs)
        return NS(data=[NS(b64_json=base64.b64encode(_png()).decode())], usage=None)

    def _transcribe(self, **kwargs):
        self.calls.append(kwargs)
        return NS(text=" Um... I I went to the shop. ", usage=NS(type="tokens", input_tokens=50, output_tokens=9))


@pytest.fixture
def fake(monkeypatch):
    client = FakeOpenAI()
    store = UsageStore(create_engine("sqlite://", poolclass=StaticPool, connect_args={"check_same_thread": False}))
    store.create()
    llm = LLM(app="talivo", client=client, store=store)
    monkeypatch.setattr(llm_service, "get_llm", lambda: llm)
    monkeypatch.setattr(image_service, "get_llm", lambda: llm)
    client.store = store
    return client


def test_json_returns_data_and_talivo_usage_shape(fake):
    fake.replies.append(_chat('{"ipa": "kat"}'))
    data, usage = llm_service.call_llm_json("Give the IPA as JSON", feature="lemma_ipa", user_id=7)
    assert data == {"ipa": "kat"}
    assert usage["prompt_tokens"] == 100 and usage["output_tokens"] == 20
    assert usage["cached_content_token_count"] == 40
    assert usage["cost_usd"] > 0 and usage["model_name"] == "gpt-5-mini"
    row = fake.store.daily(1)[0]
    assert (row["feature"], row["calls"]) == ("lemma_ipa", 1)


def test_add_usage_sums_calls():
    one = {"prompt_tokens": 10, "output_tokens": 2, "total_tokens": 12, "cost_usd": 0.5, "model_name": "m"}
    total = llm_service.add_usage(llm_service.add_usage(None, one), one)
    assert total["llm_calls"] == 2 and total["total_tokens"] == 24 and total["cost_usd"] == 1.0


def test_chat_maps_history_roles_and_uses_minimal_reasoning(fake):
    fake.replies.append(_chat("Ciao!"))
    text, _ = llm_service.call_llm_chat(
        [{"role": "assistant", "text": "Hi"}, {"role": "user", "text": "Hello"}, {"role": "user", "text": " "}],
        "Be a partner.",
    )
    call = fake.calls[0]
    assert text == "Ciao!"
    assert [m["role"] for m in call["messages"]] == ["system", "assistant", "user"]
    assert call["reasoning_effort"] == "minimal"


def test_stream_yields_deltas(fake):
    deltas = llm_service.stream_llm_chat([{"role": "user", "text": "Hi"}], "Be a partner.")
    assert "".join(deltas) == "Ciao! Come stai?"
    assert fake.store.daily(1)[0]["feature"] == "conversation"


def test_transcribe_asks_for_verbatim_speech(fake):
    text = llm_service.transcribe_audio(b"audio", mime_type="audio/mp4", language_name="English")
    call = fake.calls[0]
    assert text == "Um... I I went to the shop."
    assert call["file"][0] == "audio.m4a"
    assert "verbatim" in call["prompt"].lower() and "english" in call["prompt"].lower()


def test_caption_sends_the_image(fake):
    fake.replies.append(_chat("A small dark square sits on a plain background."))
    caption = llm_service.caption_image("Describe in English.", _png())
    parts = fake.calls[0]["messages"][-1]["content"]
    assert caption.startswith("A small dark square")
    assert parts[1]["image_url"]["url"].startswith("data:image/png;base64,")


def test_concept_image_is_a_square_webp(fake):
    image_bytes, usage = image_service.generate_concept_image("a red apple")
    assert fake.calls[0]["prompt"] == "a red apple"
    assert fake.calls[0]["size"] == "1024x1024"
    assert image_bytes[:4] == b"RIFF" and image_bytes[8:12] == b"WEBP"
    assert usage["images_generated"] == 1
    assert fake.store.daily(1)[0]["feature"] == "concept_image"


def test_usage_endpoint_needs_the_usage_key(client, monkeypatch):
    path = "/api/v1/internal/llm-usage"
    monkeypatch.delenv("LFD_USAGE_KEY", raising=False)
    assert client.get(path).status_code == 404
    monkeypatch.setenv("LFD_USAGE_KEY", "k")
    assert client.get(path, headers={"X-Usage-Key": "nope"}).status_code == 403
    response = client.get(path, headers={"X-Usage-Key": "k"})
    assert response.status_code == 200
    assert response.json()["app"] == "talivo"
