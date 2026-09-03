"""Response schemas for the CEFR progress tracks."""

from typing import Dict, Optional

from pydantic import BaseModel, Field


class CefrTrackProgress(BaseModel):
    """One track: where the user stands and what the next level costs."""

    kind: str = Field(..., description="vocabulary | theory | communication")
    value: int = Field(..., description="Current count for this track")
    level: Optional[str] = Field(
        None, description="Highest CEFR level reached; null below A1"
    )
    next_level: Optional[str] = Field(
        None, description="Next CEFR level; null at the highest level"
    )
    next_threshold: Optional[int] = Field(
        None, description="Value needed for next_level; null at the highest level"
    )
    thresholds: Dict[str, int] = Field(
        ..., description="CEFR level to required value for this track"
    )


class CefrProgressResponse(BaseModel):
    """The three tracks for one user and learning language."""

    language_code: str
    vocabulary: CefrTrackProgress
    theory: CefrTrackProgress
    communication: CefrTrackProgress
