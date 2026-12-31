"""
Theory card schemas.
"""
from typing import Literal, Optional

from pydantic import BaseModel, Field


class TheoryExample(BaseModel):
    """An example sentence with its translation."""
    text: str
    translation: str


class TheoryTable(BaseModel):
    """A small table: a header and its body rows."""
    header: list[str]
    rows: list[list[str]]


class TheoryCardContent(BaseModel):
    """The content of a theory card: title, key form, rule and an optional table on the front,
    2-3 examples on the back. Old cards have no key (the app then shows the title in the hero),
    one or two examples and a table or examples."""
    title: str
    key: Optional[str] = None
    rule: str
    table: Optional[TheoryTable] = None
    examples: list[TheoryExample] = Field(default_factory=list)
    audio: bool = False
    words: list[str] = Field(default_factory=list)
    # The card's texts in the learned language -> how each is read in Latin letters, for a learner
    # who cannot read its script yet (course_service/readings.py). Stored: the model's, for the
    # card and its questions together. Sent: those of the card's faces.
    readings: dict[str, str] = Field(default_factory=dict)


class CourseCoverageRow(BaseModel):
    """One pair's CEFR level in its latest catalog generation: its cards by state."""
    stem: str
    native: str
    learning: str
    cefr: str
    generation: int
    catalog_llm_model: str
    catalog_prompt_status: str = ""
    card_prompt_models: dict[str, dict[str, int]] = Field(default_factory=dict)
    total: int
    current: int
    older: int
    missing: int
    # The made cards by the model that made them (the admin's model filter).
    card_models: dict[str, int] = Field(default_factory=dict)
    users: int
    # Users in this level of the pair (queue.users_by_pair_level): everyone in A1, then who reached it.
    level_users: int = 0
    # The row's place when the rows go as the nightly card job makes them (queue._place_rows).
    order: int = 0
    speakers: int = 0  # of both languages together: breaks a tie in users


class CourseOverviewResponse(BaseModel):
    rows: list[CourseCoverageRow]
    text_model: str
    # Language code -> name ("English (British)"), for the pairs' full names as on the Cards tab.
    language_names: dict[str, str] = Field(default_factory=dict)
    # This API's runs take ``stale_prompts`` (the admin counts such work as to make only then).
    stale_prompts: bool = True


class TheoryQuestionResponse(BaseModel):
    """The question on the back of a card."""
    id: int
    type: str
    kind: str
    prompt: str
    explain: str
    payload: dict
    # The question's texts in the learned language -> how each is read in Latin letters.
    readings: dict[str, str] = Field(default_factory=dict)


class TheoryCardResponse(BaseModel):
    """A card as the app shows it: content, one question and the user's state."""
    id: int
    name: str
    topic: str
    category: str
    cefr: str
    step: int
    content: TheoryCardContent
    question: Optional[TheoryQuestionResponse] = None
    face_first: Literal["rule", "question"]
    leitner_bin: int
    graduated: bool


class ExampleAudioResponse(BaseModel):
    """Where the clip of one example of a card is served (made on first ask)."""
    url: str


class CourseStep(BaseModel):
    """One step of the board."""
    id: int
    name: str
    topic: str
    category: str
    cefr: str
    step: int
    title: str
    has_card: bool
    in_deck: bool
    leitner_bin: int
    graduated: bool
    due: bool
    practiced: bool = False
    # How much reviewing the bit needs: "once" or "drill"; None when not judged yet.
    repetition: Optional[str] = None
    # A new card of a level the user needs Premium for.
    locked: bool = False


class CourseBoardResponse(BaseModel):
    native_language: str
    learning_language: str
    generation: Optional[int] = None
    steps: list[CourseStep]
    # The Leitner settings the cards move by (as on the word cards' statistics).
    graduation_bin: int
    review_intervals_hours: list[int]
    review_interval_bin_8_plus_hours: int


class CourseStatusResponse(BaseModel):
    has_course: bool
    # A newer generation than the learner's, ready to start (their progress starts over); else None.
    new_generation: Optional[int] = None


class CourseReviewRequest(BaseModel):
    native_language: str
    learning_language: str
    card_ids: list[int] = Field(default_factory=list)
    topic: Optional[str] = None
    cefr: Optional[str] = None
    due_only: bool = False
    max_n: int = Field(10, ge=1, le=30)
