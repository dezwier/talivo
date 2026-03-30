"""
Schemas for grammar catalog endpoints.
"""

from typing import List, Optional

from pydantic import BaseModel


class GrammarCatalogFeatureResponse(BaseModel):
    id: int
    name: str
    cefr: str
    step: Optional[int] = None
    # Localized title/description shown in the Learn -> Grammar catalog UI.
    # Populated from `GrammarArticle` for the requested native language.
    article_title: str = ''
    article_description: str = ''
    # Number of tagged lemmas the current user has access to for this feature.
    lemma_count: int = 0


class GrammarCatalogListResponse(BaseModel):
    features: List[GrammarCatalogFeatureResponse]


class GrammarArticleResponse(BaseModel):
    title: str
    description: str
    text: str


class GrammarTaggedLemmaResponse(BaseModel):
    lemma_id: int
    concept_id: int
    term: str
    language_code: str


class GrammarTaggedLemmasResponse(BaseModel):
    count: int
    lemmas: List[GrammarTaggedLemmaResponse]

