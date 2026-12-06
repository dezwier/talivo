"""Progress of a new card's setup (lemma jobs per language, then grammar breakdown).

One row per concept while it is set up and for a day after; see card_setup_service.
"""
from __future__ import annotations

from datetime import datetime
from typing import Any

from sqlalchemy import JSON, Column
from sqlmodel import Field, SQLModel


class CardSetupState(SQLModel, table=True):
    __tablename__ = "card_setup_state"  # type: ignore[assignment]

    concept_id: int = Field(primary_key=True)
    data: dict[str, Any] = Field(sa_column=Column(JSON, nullable=False))
    updated_at: datetime = Field(index=True)
