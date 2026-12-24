"""
Lesson completion schemas.
"""
from datetime import datetime
from typing import List, Literal, Optional

from pydantic import BaseModel, Field, field_validator


class ExerciseData(BaseModel):
    """Exercise data for lesson completion."""
    lemma_id: int = Field(..., description="Lemma ID for this exercise")
    script_id: int = Field(..., description="Script ID for this exercise")
    exercise_type: str = Field(..., description="Exercise type in snake_case (e.g., 'match_info_image')")
    result: str = Field(..., description="Exercise result: 'success', 'hint', or 'fail'")
    start_time: datetime = Field(..., description="Exercise start time")
    end_time: datetime = Field(..., description="Exercise end time")

    class Config:
        json_schema_extra = {
            "example": {
                "lemma_id": 123,
                "script_id": 12,
                "exercise_type": "match_info_image",
                "result": "success",
                "start_time": "2024-01-01T10:00:00Z",
                "end_time": "2024-01-01T10:00:30Z"
            }
        }


class TheoryExerciseData(BaseModel):
    """One answer on a theory card in a lesson."""
    theory_card_id: int
    theory_question_id: Optional[int] = None
    exercise_type: Literal["theory_discovery", "theory_question"]
    result: Literal["success", "hint", "fail"]
    start_time: datetime
    end_time: datetime


class SymbolExerciseData(BaseModel):
    """One answer on a symbol (a script character, ``symbol_service``) in a lesson."""
    language_code: str = Field(..., max_length=2)
    symbol_key: str = Field(..., max_length=64)
    exercise_type: Literal["symbol_discovery", "symbol_match", "symbol_trace", "symbol_draw"]
    result: Literal["success", "hint", "fail"]
    start_time: datetime
    end_time: datetime


class UserLemmaUpdate(BaseModel):
    """Legacy update payload kept for backward compatibility."""
    lemma_id: int = Field(..., description="Lemma ID")
    script_id: int = Field(..., description="Script ID")
    last_review_time: Optional[datetime] = Field(None, description="Latest review time if any exercise succeeded")
    leitner_bin: int = Field(..., description="Updated Leitner bin (0-5)")
    next_review_at: Optional[datetime] = Field(None, description="Next review time")

    class Config:
        json_schema_extra = {
            "example": {
                "lemma_id": 123,
                "script_id": 12,
                "last_review_time": "2024-01-01T10:00:30Z",
                "leitner_bin": 1,
                "next_review_at": "2024-01-03T10:00:30Z"
            }
        }


class CompleteLessonRequest(BaseModel):
    """Request to complete a lesson."""
    user_id: int = Field(..., description="User ID")
    kind: str = Field(..., description="Lesson kind: 'new', 'learned', 'practice', or 'all'")
    client_lesson_id: Optional[str] = Field(
        default=None,
        max_length=64,
        description="The app's own id of this lesson; sending it again records nothing twice",
    )
    native_language: Optional[str] = Field(
        default=None,
        max_length=2,
        description="The native language the lesson was made for (as sent to /lessons/generate); "
        "theory cards are checked against it, else against the user's current one",
    )
    exercises: List[ExerciseData] = Field(..., description="List of exercises completed (excluding discovery/summary)")
    theory_exercises: List[TheoryExerciseData] = Field(
        default_factory=list, description="Answers on theory cards in this lesson"
    )
    symbol_exercises: List[SymbolExerciseData] = Field(
        default_factory=list, description="Answers on symbols (script characters) in this lesson"
    )
    user_lemmas: Optional[List[UserLemmaUpdate]] = Field(
        default_factory=list,
        description="Legacy field (optional) - backend calculates script-level SRS from exercises"
    )

    @field_validator('kind')
    @classmethod
    def validate_kind(cls, v: str) -> str:
        """Validate that kind is one of the allowed values."""
        if v not in ('new', 'learned', 'practice', 'all'):
            raise ValueError("kind must be 'new', 'learned', 'practice', or 'all'")
        return v

    class Config:
        json_schema_extra = {
            "example": {
                "user_id": 1,
                "kind": "new",
                "exercises": [
                    {
                        "lemma_id": 123,
                        "script_id": 12,
                        "exercise_type": "match_info_image",
                        "result": "success",
                        "start_time": "2024-01-01T10:00:00Z",
                        "end_time": "2024-01-01T10:00:30Z"
                    }
                ],
                "user_lemmas": [
                    {
                        "lemma_id": 123,
                        "script_id": 12,
                        "last_review_time": "2024-01-01T10:00:30Z",
                        "leitner_bin": 1,
                        "next_review_at": "2024-01-03T10:00:30Z"
                    }
                ]
            }
        }


class PackStatusResponse(BaseModel):
    """A free user's vocab packs: how far the free pack is, and the premium one after it. All null
    (0) for Premium and without a free pack."""
    pack: Optional[str] = Field(None, description="The free pack they are in, e.g. A1.1")
    started_count: int = Field(0, description="Cards of it they started")
    card_count: int = Field(0, description="Cards of it a lesson can bring")
    finished_pack: Optional[str] = Field(None, description="e.g. A1.1; null while cards are left to start")
    next_pack: Optional[str] = Field(None, description="e.g. A1.2")


class PackPreviewCard(BaseModel):
    term: str = Field(..., description="The word in the learning language")
    translation: str
    image_url: str


class PackPreviewResponse(BaseModel):
    """The first cards with a picture of a vocab pack; no pack and no cards when there is none."""
    pack: Optional[str] = Field(None, description="e.g. A1.2")
    cards: list[PackPreviewCard] = Field(default_factory=list)


class CompleteLessonResponse(BaseModel):
    """Response from lesson completion."""
    message: str = Field(..., description="Success message")
    created_exercises_count: int = Field(..., description="Number of exercise records created")
    updated_user_lemmas_count: int = Field(..., description="Number of user lemma-script rows updated/created")
    updated_theory_cards_count: int = Field(0, description="Number of theory cards whose Leitner state was updated")
    updated_symbol_cards_count: int = Field(0, description="Number of symbols whose Leitner state was updated")

    class Config:
        json_schema_extra = {
            "example": {
                "message": "Lesson completed successfully",
                "created_exercises_count": 5,
                "updated_user_lemmas_count": 3
            }
        }




