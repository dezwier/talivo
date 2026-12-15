"""Grammar catalog and grammar-pair analytics schemas."""

from typing import List, Optional

from pydantic import BaseModel, Field


class GrammarLemmaDimensionsLanguageRow(BaseModel):
    """Native–learning pair present in grammar_catalog (for admin Grammar chart filters).

    ``language_code`` is the pair stem (``en-it``); ``language_name`` is a display label.
    """

    language_code: str
    language_name: str
    tagged_lemma_count: int = Field(
        ...,
        ge=0,
        description="Distinct lemmas with ≥1 grammar tag in this pair (non-empty term)",
    )

class GrammarLemmaDimensionsResponse(BaseModel):
    """Filter dimensions for grammar feature / lemma counts."""

    languages: List[GrammarLemmaDimensionsLanguageRow]
    cefr_levels: List[str]
    categories: List[str] = Field(
        ...,
        description="First segment of grammar_catalog.name before '.', sorted (matches mobile app)",
    )

class GrammarFeatureLemmaCountRow(BaseModel):
    grammar_catalog_id: int
    feature_name: str
    lemma_count: int = Field(..., ge=0)
    cefr: str = Field(..., description="grammar_catalog.cefr")
    step: Optional[int] = Field(None, description="YAML order within the native–learning pair; nulls sort last in admin UI")
    category_key: str = Field(
        ...,
        description="First segment of feature_name before '.' (matches mobile grammar category)",
    )

class GrammarFeatureLemmaCountsResponse(BaseModel):
    rows: List[GrammarFeatureLemmaCountRow]

class GrammarFeatureReadTotalRow(BaseModel):
    grammar_catalog_id: int
    total_read_seconds: int = Field(
        ...,
        ge=0,
        description="Sum of user_grammar.total_read_seconds for this feature (all users, all article locales)",
    )
    reader_count: int = Field(
        ...,
        ge=0,
        description="Distinct users with total_read_seconds > 0 for any article under this catalog",
    )
    favorite_count: int = Field(
        ...,
        ge=0,
        description="Count of user_grammar rows with is_favorite true (per user×article locale) under this catalog",
    )

class GrammarFeatureReadTotalsResponse(BaseModel):
    rows: List[GrammarFeatureReadTotalRow]

class GrammarPairOverviewLanguageRow(BaseModel):
    language_code: str
    language_name: str

class GuideStates(BaseModel):
    """Lessons of a Guides row by state (guide_queue)."""

    current: int = 0
    older: int = 0
    missing: int = 0


class GrammarPairOverviewRow(BaseModel):
    pair_key: str
    native_language_code: str
    native_language_name: str
    learning_language_code: str
    learning_language_name: str
    cefr: str = Field(..., description="CEFR band for this pair+level row")
    user_count: int = Field(
        ...,
        ge=0,
        description=(
            "Learners at this CEFR or any later catalog band on the pair "
            "(an A2 learner also counts for A1)"
        ),
    )
    read_count: int = Field(
        ...,
        ge=0,
        description="Finished article lessons for this pair+CEFR (user×article with is_read)",
    )
    lesson_count: int = Field(..., ge=0)
    article_count: int = Field(..., ge=0)
    quiz_article_count: int = Field(..., ge=0)
    quiz_question_count: int = Field(..., ge=0)
    lessons: GuideStates = Field(
        default_factory=GuideStates,
        description="Lessons by article: by the current text model, only by another, none yet",
    )
    quizzes: GuideStates = Field(
        default_factory=GuideStates,
        description="Lessons by quiz: on the current text model's article, only on another's, none yet",
    )
    lessons_to_make: int = Field(0, ge=0, description="What this row's Generate lessons button makes")
    quizzes_to_make: int = Field(0, ge=0, description="What this row's Generate quizzes button makes")
    catalog_state: str = Field(
        "missing",
        description="The pair's catalog: current (by the current text model), older (another or unrecorded), missing",
    )
    catalog_model: Optional[str] = Field(None, description="The text model that wrote the pair's catalog, if recorded")
    catalog_to_make: int = Field(0, ge=0, description="1 on the row of a pair with users and no catalog")


class GrammarPairOverviewResponse(BaseModel):
    """Guides tab coverage: one row per native–learning pair and CEFR band."""

    rows: List[GrammarPairOverviewRow]
    cefr_levels: List[str]
    native_languages: List[GrammarPairOverviewLanguageRow]
    learning_languages: List[GrammarPairOverviewLanguageRow]
    models: List[str] = []
    text_model: str = Field("", description="The text model generating makes lessons and quizzes with")
