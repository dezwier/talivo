"""Time-series and dimension analytics schemas."""

from typing import List, Literal, Optional

from pydantic import BaseModel, Field


class DailyCountBucket(BaseModel):
    """Single day bucket for time-series analytics."""

    date: str = Field(..., description="Calendar date YYYY-MM-DD (UTC bucket)")
    count: int = Field(..., ge=0)

class ConceptsOverTimeResponse(BaseModel):
    """Daily concept creation counts."""

    buckets: List[DailyCountBucket]

class ExercisesOverTimeResponse(BaseModel):
    """Daily exercise completion counts (by end_time)."""

    buckets: List[DailyCountBucket]

class ExercisesByHourBucket(BaseModel):
    """One bucket for exercise counts (learner-local clock)."""

    slot: int = Field(
        ...,
        ge=0,
        description=(
            "Bucket index: hour 0–23 / half-hour 0–47; weekday 0–6 (Mon–Sun); "
            "day of month 0–30 (day 1–31); day of year 0–365 (DOY 1–366)"
        ),
    )
    success_count: int = Field(..., ge=0)
    hint_count: int = Field(..., ge=0)
    fail_count: int = Field(..., ge=0)

class ExercisesByHourResponse(BaseModel):
    """Stacked bar data: exercises grouped in each learner's local timezone."""

    breakdown: Literal["time_of_day", "weekday", "day_of_month", "day_of_year"] = Field(
        ...,
        description="How end_time is bucketed in local wall time",
    )
    granularity: Optional[Literal["hour", "half_hour"]] = Field(
        None,
        description="Only set when breakdown is time_of_day",
    )
    slot_count: int = Field(..., description="Number of buckets (dense series)")
    buckets: List[ExercisesByHourBucket]

class ExerciseDimensionsLanguageRow(BaseModel):
    language_code: str
    language_name: str

class ExerciseDimensionsResponse(BaseModel):
    """Distinct exercise types and languages (for Learn tab filters)."""

    exercise_types: List[str]
    languages: List[ExerciseDimensionsLanguageRow]

class UserDimensionsResponse(BaseModel):
    """Distinct native and learning languages on user profiles (User tab filters)."""

    native_languages: List[ExerciseDimensionsLanguageRow]
    learning_languages: List[ExerciseDimensionsLanguageRow]

class LanguageCatalogRow(BaseModel):
    """Teaching language in the catalog (admin config checklist)."""

    code: str
    name: str

class LanguageCatalogResponse(BaseModel):
    """All teaching languages for admin configuration."""

    languages: List[LanguageCatalogRow]

class UsersOverTimeResponse(BaseModel):
    """Daily new user counts (by created_at)."""

    buckets: List[DailyCountBucket]
