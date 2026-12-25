"""The vocab packs that follow a language's own card order (concept_service/pack_view.py)."""
from sqlmodel import Field, SQLModel


class PackLanguageOrder(SQLModel, table=True):
    """One row per pack of a level a learning language orders itself: the pack holds the cards
    whose ``lemma.pack_place`` is ``first_place`` .. ``first_place + 99``."""
    __tablename__ = "pack_language_order"

    language_code: str = Field(foreign_key="languages.code", primary_key=True, max_length=2)
    topic_id: int = Field(foreign_key="topic.id", primary_key=True, ondelete="CASCADE")
    band: str = Field(max_length=4)  # A1, A2, ...
    first_place: int
    # The level's last pack: it also takes the level's cards without a place.
    is_last: bool = Field(default=False)
