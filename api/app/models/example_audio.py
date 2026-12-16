"""
Example audio: one stored clip per language and spoken sentence (a theory card's example).
"""
from datetime import datetime

from sqlmodel import Field, SQLModel


class ExampleAudio(SQLModel, table=True):
    """The clip of one example sentence in one language (course_service/example_audio.py).

    Keyed by the language and ``text_key`` (``audio_clips.text_key`` of the sentence), so cards
    and regenerations with the same sentence share it and a new sentence gets its own.
    ``asset_path`` is the served ``/assets/audio/examples/{language}/{text_key}.mp3``; ``mtime``
    (unix seconds) is the URL's ?v= cache-buster.
    """
    __tablename__ = "example_audio"

    language_code: str = Field(foreign_key="languages.code", primary_key=True, max_length=2)
    text_key: str = Field(primary_key=True, max_length=16)
    asset_path: str = Field(max_length=255)
    mtime: int
    created_at: datetime = Field(default_factory=datetime.utcnow)
