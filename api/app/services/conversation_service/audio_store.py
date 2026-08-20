"""Store and serve Chat TTS privately via the API (not public CDN JSON)."""
from __future__ import annotations

import hashlib
import hmac
import logging
import time
from pathlib import Path
from typing import Optional

from sqlmodel import Session

from app.core.config import settings
from app.core.exceptions import InfrastructureError, ValidationError
from app.models.models import AiMessage
from app.services.audio_service import (
    generate_audio_with_google_tts,
    language_has_tts_support,
)
from app.services.object_storage import (
    delete_object,
    get_object_bytes,
    object_storage_enabled,
    put_public_bytes,
)
from app.utils.assets_utils import ensure_assets_directory
from app.utils.text_utils import strip_emojis

logger = logging.getLogger(__name__)


def legacy_public_chat_audio_path(message_id: int) -> str:
    """Guessable CDN path used by the first chat deploy. Read/delete only."""
    return f"/assets/chat/{message_id}.mp3"


def private_chat_audio_object_key(message_id: int) -> str:
    """Unguessable R2 key. Chat audio must not sit at sequential /assets/ URLs."""
    digest = hmac.new(
        (settings.secret_key or "").encode("utf-8"),
        f"chat-audio:{message_id}".encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()
    return f"private/chat/{digest}.mp3"


def chat_audio_asset_path(message_id: int) -> str:
    return legacy_public_chat_audio_path(message_id)


def _chat_audio_file_path(message_id: int) -> Path:
    assets_dir = ensure_assets_directory(
        subdirectories=["chat"],
        allow_local_fallback=False,
    )
    return assets_dir / "chat" / f"{message_id}.mp3"


def message_audio_bytes(message_id: int) -> Optional[bytes]:
    if object_storage_enabled():
        private = get_object_bytes(private_chat_audio_object_key(message_id))
        if private:
            return private
        return get_object_bytes(legacy_public_chat_audio_path(message_id))
    path = _chat_audio_file_path(message_id)
    if path.exists():
        return path.read_bytes()
    return None


def delete_message_audio(message_id: int) -> None:
    if object_storage_enabled():
        delete_object(private_chat_audio_object_key(message_id))
        delete_object(legacy_public_chat_audio_path(message_id))
        return
    path = _chat_audio_file_path(message_id)
    try:
        if path.exists():
            path.unlink()
    except OSError:
        logger.warning("Failed to delete chat audio %s", path)


def synthesize_assistant_audio(
    session: Session,
    message: AiMessage,
    language_code: str,
) -> bool:
    """TTS the assistant text and stamp audio_mtime. Returns True if stored.

    Failures are logged and return False so the text turn still succeeds.
    """
    if message.id is None:
        return False
    if not language_has_tts_support(language_code):
        logger.info("Skipping chat TTS: no voice for language %s", language_code)
        return False
    text = strip_emojis((message.text or "").strip())
    if not text:
        return False
    try:
        audio_bytes = generate_audio_with_google_tts(text, language_code)
    except (InfrastructureError, ValidationError) as exc:
        logger.warning("Chat TTS skipped for message %s: %s", message.id, exc)
        return False
    except Exception:
        logger.exception("Chat TTS failed for message %s", message.id)
        return False
    mtime = int(time.time())
    if object_storage_enabled():
        put_public_bytes(
            private_chat_audio_object_key(message.id),
            audio_bytes,
            "audio/mpeg",
        )
    else:
        path = _chat_audio_file_path(message.id)
        try:
            path.write_bytes(audio_bytes)
        except Exception as exc:
            logger.error("Failed to save chat audio %s: %s", message.id, exc)
            return False
    message.audio_mtime = mtime
    session.add(message)
    session.flush()
    return True
