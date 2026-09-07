"""Unit tests for Gemini native concept image generation."""
import base64
import io

from PIL import Image as PILImage

from app.core.config import settings
from app.services.image_service import service as image_service
from app.services.platform_config import reset_cache_for_tests
from app.services.platform_config.registry import DEFAULT_GEMINI_IMAGE_MODEL


def _tiny_png_b64() -> str:
    buf = io.BytesIO()
    PILImage.new("RGB", (8, 8), color=(10, 20, 30)).save(buf, format="PNG")
    return base64.b64encode(buf.getvalue()).decode()


class _FakeResponse:
    def __init__(self, payload: dict, status_code: int = 200):
        self._payload = payload
        self.status_code = status_code
        self.ok = status_code == 200
        self.text = ""
        self.headers = {}

    def json(self):
        return self._payload


def test_generate_image_uses_gemini_generate_content(monkeypatch):
    captured: dict = {}

    def _fake_post(url, json=None, headers=None, timeout=None):
        captured["url"] = url
        captured["json"] = json
        captured["headers"] = headers
        captured["timeout"] = timeout
        return _FakeResponse(
            {
                "candidates": [
                    {
                        "content": {
                            "parts": [
                                {"text": "ok"},
                                {"inlineData": {"mimeType": "image/png", "data": _tiny_png_b64()}},
                            ]
                        }
                    }
                ]
            }
        )

    monkeypatch.setattr(settings, "google_gemini_api_key", "test-key")
    monkeypatch.setattr(image_service.requests, "post", _fake_post)
    reset_cache_for_tests()

    image_bytes, usage = image_service.generate_image_with_gemini("a red apple")

    assert f"models/{DEFAULT_GEMINI_IMAGE_MODEL}:generateContent" in captured["url"]
    assert "openai/images" not in captured["url"]
    gen = captured["json"]["generationConfig"]
    assert gen["responseModalities"] == ["TEXT", "IMAGE"]
    assert gen["imageConfig"]["aspectRatio"] == "1:1"
    assert gen["imageConfig"]["imageSize"] == "1K"
    assert captured["json"]["contents"][0]["parts"][0]["text"] == "a red apple"
    assert image_bytes[:2] == b"\xff\xd8"  # JPEG after square crop/encode
    assert usage["model_name"] == DEFAULT_GEMINI_IMAGE_MODEL
    assert usage["images_generated"] == 1
