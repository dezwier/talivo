"""
A user's deck of theory cards with the Leitner state, like UserLemmaScript for word cards.
"""
from datetime import datetime
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import Field, SQLModel


class UserTheoryCard(SQLModel, table=True):
    """One theory card in a user's deck."""

    __tablename__ = "user_theory_card"
    __table_args__ = (UniqueConstraint("user_id", "theory_card_id", name="uq_user_theory_card"),)

    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    theory_card_id: int = Field(foreign_key="theory_card.id", index=True)
    created_time: datetime = Field(default_factory=datetime.utcnow)
    last_review_time: Optional[datetime] = None
    leitner_bin: int = Field(default=0)
    next_review_at: Optional[datetime] = Field(default=None, index=True)
    graduated_at: Optional[datetime] = None
    # Set when a practice lesson answers one of the card's questions (the Course path's practice
    # stop is done); never touches the Leitner state.
    practiced_at: Optional[datetime] = None
