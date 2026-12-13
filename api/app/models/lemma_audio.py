"""
Lemma audio clips: one stored clip per lemma and spoken text.
"""
from datetime import datetime

from sqlmodel import Field, SQLModel


class LemmaAudio(SQLModel, table=True):
    """The clip of one text of a lemma (lemma_service/audio_clips.py decides who hears it).

    ``text_key`` identifies the text the learner is shown (``audio_clips.text_key``).
    ``asset_path`` is the served /assets/... path: ``/assets/audio/{lemma_id}.mp3`` for the
    clips from before clips were kept per text, ``/assets/audio/{lemma_id}/{text_key}.mp3``
    for later ones. ``mtime`` (unix seconds) is the URL's ?v= cache-buster.
    """
    __tablename__ = "lemma_audio"

    lemma_id: int = Field(foreign_key="lemma.id", primary_key=True, ondelete="CASCADE")
    text_key: str = Field(primary_key=True, max_length=16)
    asset_path: str = Field(max_length=255)
    mtime: int
    created_at: datetime = Field(default_factory=datetime.utcnow)
