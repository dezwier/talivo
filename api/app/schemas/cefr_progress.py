"""Response schemas for skill XP tracks and overall CEFR milestones."""

from typing import List, Optional

from pydantic import BaseModel, Field


class SkillXpSource(BaseModel):
    """One activity that contributed XP to a skill."""

    kind: str = Field(
        ...,
        description=(
            "learn_word_card | word_bin_advance | graduate_word | "
            "learn_sentence_card | sentence_bin_advance | graduate_sentence | "
            "complete_lesson | standalone_exercise_success | word_sent"
        ),
    )
    count: int
    xp: int


class SkillXpProgress(BaseModel):
    """One skill: RuneScape-style XP and numeric level (1–99)."""

    kind: str = Field(..., description="vocabulary | theory | communication")
    xp: int = Field(..., description="Current XP total for this skill")
    level: int = Field(..., description="Skill level 1–99")
    xp_into_level: int = Field(
        ..., description="XP earned inside the current level"
    )
    xp_to_next: int = Field(
        ..., description="XP remaining to the next level; 0 at 99"
    )
    sources: List[SkillXpSource] = Field(
        default_factory=list,
        description="Activity counts that make up this skill's XP",
    )


class CefrMilestoneProgress(BaseModel):
    """One requirement toward the next overall CEFR band."""

    kind: str = Field(..., description="cards | lessons | exercises | talks")
    current: int
    target: int
    complete: bool


class OverallCefrProgress(BaseModel):
    """Language-wide CEFR, latched so catalog growth cannot demote."""

    level: Optional[str] = Field(
        None, description="Highest CEFR reached; null below A1"
    )
    next_level: Optional[str] = Field(
        None, description="Next CEFR; null at C2"
    )
    milestones: List[CefrMilestoneProgress] = Field(
        default_factory=list,
        description="Progress on the band that unlocks next_level (C2 leftovers at cap)",
    )


class CefrProgressResponse(BaseModel):
    """XP tracks plus overall CEFR for one user and learning language."""

    language_code: str
    cefr: OverallCefrProgress
    vocabulary: SkillXpProgress
    theory: SkillXpProgress
    communication: SkillXpProgress
