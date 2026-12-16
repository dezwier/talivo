"""The sound of a theory card's examples: one clip per language and spoken sentence.

The app asks for one example of a card it shows; only that stored sentence is spoken, never text
from the client. A clip is stored like a lemma's (``lemma_service/audio_clips.py``): the MP3 in
R2 when object storage is on, else on the assets volume, indexed by an ``example_audio`` row
(language, key of the text, served path, mtime). Cards and regenerations that say the same
sentence share its clip; a new sentence gets its own (old clips stay).
"""
from __future__ import annotations

import time
from typing import Optional

from sqlalchemy.exc import IntegrityError
from sqlmodel import Session

from app.core.exceptions import ValidationError
from app.models.models import ExampleAudio
from app.services import audio_service
from app.services.lemma_service.audio_clips import audio_bytes, text_key, write_audio_bytes
from app.services.object_storage import public_asset_url
from app.utils.text_utils import strip_emojis


def example_asset_path(language_code: str, key: str) -> str:
    return f"/assets/audio/examples/{language_code}/{key}.mp3"


def clip_url(clip: ExampleAudio) -> Optional[str]:
    return public_asset_url(clip.asset_path, version=clip.mtime)


def clip_bytes(clip: ExampleAudio) -> Optional[bytes]:
    return audio_bytes(clip.asset_path)


def get_clip(session: Session, language_code: str, text: str) -> Optional[ExampleAudio]:
    return session.get(ExampleAudio, (language_code, text_key(text)))


def ensure_clip(session: Session, language_code: str, text: str) -> ExampleAudio:
    """The clip of ``text`` in this language, made with TTS on first ask; the caller has checked
    that the language has TTS (``audio_service.language_has_tts_support``) and commits.

    Before TTS the session commits what it read, so no DB connection waits on Google. Raises
    ``ValidationError`` when nothing can be spoken."""
    clip = get_clip(session, language_code, text)
    if clip is not None:
        return clip
    spoken = strip_emojis((text or "").replace("`", "").strip())
    if not spoken:
        raise ValidationError("The example has no text to speak")
    session.commit()  # ends the read: the connection goes back to the pool during TTS
    data = audio_service.generate_audio_with_google_tts(spoken, language_code)
    key = text_key(text)
    path = example_asset_path(language_code, key)
    write_audio_bytes(path, data)
    try:
        with session.begin_nested():
            session.add(ExampleAudio(language_code=language_code, text_key=key, asset_path=path, mtime=int(time.time())))
    except IntegrityError:  # a concurrent first ask made the same clip (same path)
        pass
    session.flush()
    made = session.get(ExampleAudio, (language_code, key))
    assert made is not None
    return made
