"""The sound of a symbol: the symbol itself, spoken, stored like a theory card's example clip
(``course_service/example_audio.py``: one clip per language and spoken text)."""
from typing import Optional

from sqlmodel import Session

from app.services.course_service import example_audio
from app.services.symbol_service.content import _code, symbol


def spoken_text(language: str, key: str) -> Optional[str]:
    """What is spoken for the symbol: its ``say`` text, else its own stored character(s). None
    for an unknown key and for a symbol without a sound of its own (``silent``)."""
    found = symbol(language, key)
    if found is None or found.silent:
        return None
    return found.say or found.symbol


def clip_url(session: Session, language: str, text: str) -> str:
    """Where the clip of ``text`` (from ``spoken_text``) is served, made with TTS on first ask.
    The caller has checked that the language has TTS, and commits. Raises ``ValidationError``
    when nothing can be spoken."""
    clip = example_audio.ensure_clip(session, _code(language), text)
    return example_audio.clip_url(clip) or clip.asset_path
