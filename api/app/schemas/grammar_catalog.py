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


class GrammarCatalogListResponse(BaseModel):
    features: List[GrammarCatalogFeatureResponse]


class GrammarArticleResponse(BaseModel):
    title: str
    description: str
    text: str

