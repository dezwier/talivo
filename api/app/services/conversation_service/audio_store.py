"""Store and serve Chat TTS privately via the API (not public CDN JSON)."""
from __future__ import annotations

import logging
import time
from pathlib import Path
from typing import Optional

from sqlmodel import Session

from app.core.database import engine
from app.core.exceptions import InfrastructureError, ValidationError
from app.models.models import AiMessage
from app.services.audio_service import (
    generate_audio_with_google_tts,
    language_has_tts_support,
)
from app.services.object_storage import (
    get_object_bytes,
    object_exists,
    object_storage_enabled,
    put_public_bytes,
)
from app.utils.assets_utils import ensure_assets_directory
from app.utils.text_utils import strip_emojis

logger = logging.getLogger(__name__)

AUDIO_MIME_MP3 = "audio/mpeg"
AUDIO_MIME_WAV = "audio/wav"


def chat_audio_asset_path(message_id: int, *, wav: bool = False) -> str:
    suffix = "wav" if wav else "mp3"
    return f"/assets/chat/{message_id}.{suffix}"


def _chat_audio_file_path(message_id: int, *, wav: bool = False) -> Path:
    assets_dir = ensure_assets_directory(
        subdirectories=["chat"],
        allow_local_fallback=False,
    )
    suffix = "wav" if wav else "mp3"
    return assets_dir / "chat" / f"{message_id}.{suffix}"


def message_audio_bytes(message_id: int) -> Optional[bytes]:
    if object_storage_enabled():
        wav = get_object_bytes(chat_audio_asset_path(message_id, wav=True))
        if wav:
            return wav
        return get_object_bytes(chat_audio_asset_path(message_id))
    wav_path = _chat_audio_file_path(message_id, wav=True)
    if wav_path.exists():
        return wav_path.read_bytes()
    path = _chat_audio_file_path(message_id)
    if path.exists():
        return path.read_bytes()
    return None


def message_audio_mime(message_id: int) -> str:
    if object_storage_enabled():
        if object_exists(chat_audio_asset_path(message_id, wav=True)):
            return AUDIO_MIME_WAV
        return AUDIO_MIME_MP3
    if _chat_audio_file_path(message_id, wav=True).exists():
        return AUDIO_MIME_WAV
    return AUDIO_MIME_MP3


def delete_message_audio(message_id: int) -> None:
    if object_storage_enabled():
        return
    for wav in (False, True):
        path = _chat_audio_file_path(message_id, wav=wav)
        try:
            if path.exists():
                path.unlink()
        except OSError:
            logger.warning("Failed to delete chat audio %s", path)


def synthesize_speech_bytes(text: str, language_code: str) -> Optional[bytes]:
    """Google Cloud TTS → MP3 bytes. None when the language has no voice or TTS fails."""
    if not language_has_tts_support(language_code):
        logger.info("Skipping chat TTS: no voice for language %s", language_code)
        return None
    spoken = strip_emojis((text or "").strip())
    if not spoken:
        return None
    try:
        return generate_audio_with_google_tts(spoken, language_code)
    except (InfrastructureError, ValidationError) as exc:
        logger.warning("Chat TTS skipped: %s", exc)
        return None
    except Exception:
        logger.exception("Chat TTS failed")
        return None


def persist_message_audio_bytes(
    message_id: int,
    audio_bytes: bytes,
    *,
    mime_type: str = AUDIO_MIME_MP3,
) -> bool:
    """Write audio to R2/disk. Does not touch the DB."""
    if not audio_bytes or message_id is None:
        return False
    wav = mime_type == AUDIO_MIME_WAV
    try:
        if object_storage_enabled():
            put_public_bytes(
                chat_audio_asset_path(message_id, wav=wav),
                audio_bytes,
                mime_type,
            )
            return True
        path = _chat_audio_file_path(message_id, wav=wav)
        path.write_bytes(audio_bytes)
        return True
    except Exception:
        logger.exception("Failed to save chat audio %s", message_id)
        return False


def persist_and_stamp_message_audio(
    message_id: int,
    audio_bytes: bytes,
    mime_type: str = AUDIO_MIME_MP3,
) -> None:
    """Background task: store bytes, then stamp audio_mtime on a fresh session."""
    if not persist_message_audio_bytes(message_id, audio_bytes, mime_type=mime_type):
        return
    try:
        with Session(engine) as session:
            message = session.get(AiMessage, message_id)
            if message is None:
                return
            message.audio_mtime = int(time.time())
            session.add(message)
            session.commit()
    except Exception:
        logger.exception("Failed to stamp chat audio mtime for %s", message_id)


def synthesize_assistant_audio(
    session: Session,
    message: AiMessage,
    language_code: str,
) -> bool:
    """TTS the assistant text and stamp audio_mtime. Returns True if stored.

    Failures are logged and return False so the text turn still succeeds.
    Used as a GET-audio fallback when the turn response skipped waiting on R2.
    """
    if message.id is None:
        return False
    audio_bytes = synthesize_speech_bytes(message.text or "", language_code)
    if not audio_bytes:
        return False
    if not persist_message_audio_bytes(message.id, audio_bytes):
        return False
    message.audio_mtime = int(time.time())
    session.add(message)
    session.flush()
    return True
