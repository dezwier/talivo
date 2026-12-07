"""Talivo's Firebase App Check paths, on the shared lfd-app-check (learnfromdata shared/app_check/SPEC.md).

Report mode by default: every request is checked and counted, none rejected. With
APP_CHECK_ENFORCE=1 on Railway, the ENFORCE prefixes need a valid token (403 app_check_failed).
Talivo has no deployed web build, so the app's paths can all be enforced.
"""
from __future__ import annotations

from typing import Any

# What costs money per request (LLM, image, TTS, speech) or is heavy (PDF export), and only
# the mobile app calls. Not /concept-image/upload: the web admin uploads card images there.
ENFORCE = [
    "/api/v1/lemma/generate",  # lemma, IPA, description and batch generation (LLM)
    "/api/v1/lemmas/generate",  # lemma generation for a concept (LLM)
    "/api/v1/lemma-audio/generate",  # text-to-speech
    "/api/v1/concept-image/generate",  # image generation and captions
    "/api/v1/grammar-breakdown",  # the breakdown is generated on first read (LLM)
    "/api/v1/grammar-catalog",  # articles and practice questions (LLM)
    "/api/v1/conversations",  # conversation turns: LLM, speech-to-text, text-to-speech
    "/api/v1/flashcard-export/pdf",  # headless Chromium per export
    "/api/v1/auth/upload-profile-image",  # uploads
]

# Called by something other than the app: never checked nor counted.
EXEMPT = [
    "/api/v1/admin",  # the web admin
    "/api/v1/internal",  # LLM usage for the learnfromdata platform, behind X-Usage-Key
    "/api/v1/feedback",  # the website's feedback form
    "/assets",  # static media (images, audio) loaded by URL, without headers
]


def app_check_options() -> dict[str, Any]:
    return {"enforce": ENFORCE, "exempt": EXEMPT}
