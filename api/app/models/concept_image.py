"""
Concept image versions: one stored image per concept and AI image model.
"""
from datetime import datetime

from sqlmodel import Field, SQLModel


class ConceptImage(SQLModel, table=True):
    """One model's image of a concept (ai_model_service picks which one a user sees).

    ``asset_path`` is the served /assets/... path: ``/assets/{id}.webp`` for the images stored
    before versioning (model gpt-5-mini), ``/assets/{id}/{model}.webp`` for later ones.
    ``mtime`` (unix seconds) is the URL's ?v= cache-buster.
    """
    __tablename__ = "concept_image"

    concept_id: int = Field(foreign_key="concept.id", primary_key=True, ondelete="CASCADE")
    model: str = Field(primary_key=True, max_length=64)
    asset_path: str = Field(max_length=255)
    mtime: int
    created_at: datetime = Field(default_factory=datetime.utcnow)
