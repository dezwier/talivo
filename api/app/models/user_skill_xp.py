"""Per-user, per-language XP for one of the three progress skills."""
from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel

SKILL_VOCABULARY = "vocabulary"
SKILL_THEORY = "theory"
SKILL_COMMUNICATION = "communication"
SKILL_KINDS = (SKILL_VOCABULARY, SKILL_THEORY, SKILL_COMMUNICATION)


class UserSkillXp(SQLModel, table=True):
    """Running XP total for one (user, learning language, skill)."""

    __tablename__ = "user_skill_xp"
    __table_args__ = (
        UniqueConstraint(
            "user_id",
            "language_code",
            "skill",
            name="uq_user_skill_xp_user_lang_skill",
        ),
    )

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    language_code: str = Field(foreign_key="languages.code", max_length=2, index=True)
    skill: str = Field(max_length=32, index=True)
    xp: int = Field(default=0)
    updated_at: datetime = Field(default_factory=datetime.utcnow)
