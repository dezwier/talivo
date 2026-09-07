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

class GrammarPairOverviewResponse(BaseModel):
    """Guides tab coverage: one row per native–learning pair and CEFR band."""

    rows: List[GrammarPairOverviewRow]
    cefr_levels: List[str]
    native_languages: List[GrammarPairOverviewLanguageRow]
    learning_languages: List[GrammarPairOverviewLanguageRow]
    models: List[str] = []
