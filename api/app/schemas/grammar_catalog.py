"""
Schemas for grammar catalog endpoints.
"""

from datetime import datetime
from typing import Any, List, Optional

from pydantic import BaseModel, Field


class GrammarCatalogFeatureResponse(BaseModel):
    id: int
    name: str
    cefr: str
    step: Optional[int] = None
    # Title/description shown in the Learn -> Grammar catalog UI.
    # Title comes from the LLM article when present, otherwise a readable YAML name.
    # Description prefers the LLM article blurb, then the YAML catalog blurb.
    article_title: str = ''
    article_description: str = ''
    # Number of tagged lemmas the current user has access to for this feature.
    lemma_count: int = 0
    # When authenticated: total completed read time reached threshold (see GRAMMAR_ARTICLE_READ_SECONDS).
    article_read: bool = False
    # When authenticated: user marked this article as favorite.
    article_favorite: bool = False


class GrammarCatalogListResponse(BaseModel):
    features: List[GrammarCatalogFeatureResponse]
    catalog_model: Optional[str] = None
    latest_catalog_model: Optional[str] = None
    catalog_models: List[str] = Field(default_factory=list)
    update_available: bool = False


class GrammarCatalogOnboardBody(BaseModel):
    model: Optional[str] = None


class GrammarArticleResponse(BaseModel):
    id: int
    title: str
    description: str
    text: str
    total_read_seconds: int = 0
    article_read: bool = False
    quiz: Optional[dict[str, Any]] = None


class GrammarArticleFavoriteBody(BaseModel):
    is_favorite: bool = Field(..., description="Whether this article is a favorite for the user.")


class GrammarArticleReadBody(BaseModel):
    is_read: bool = Field(..., description="Whether to mark the article as read in the catalog.")


class GrammarReadingSessionBody(BaseModel):
    credit_read_seconds: bool = Field(
        default=True,
        description=(
            "When true, the closed segment counts toward the article-read threshold. "
            "Quiz-only sessions pass false so practice cannot mark the article read."
        ),
    )


class GrammarReadingProgressResponse(BaseModel):
    grammar_article_id: int
    total_read_seconds: int
    article_read: bool


class GrammarQuestionAnswerBody(BaseModel):
    succeeded: bool


class GrammarQuestionAnswerResponse(BaseModel):
    id: int
    grammar_question_id: int
    succeeded: bool
    answered_at: datetime


class GrammarQuestionFeedbackBody(BaseModel):
    liked: bool = False
    disliked: bool = False


class GrammarQuestionFeedbackResponse(BaseModel):
    id: int
    grammar_question_id: int
    liked: bool
    disliked: bool


class GrammarPracticeSessionResponse(BaseModel):
    status: str
    questions: list[dict[str, Any]] = Field(default_factory=list)


class GrammarTaggedLemmaResponse(BaseModel):
    lemma_id: int
    concept_id: int
    term: str
    language_code: str
    image_url: Optional[str] = None


class GrammarTaggedLemmasResponse(BaseModel):
    count: int
    lemmas: List[GrammarTaggedLemmaResponse]
