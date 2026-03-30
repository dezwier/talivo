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


class GrammarCatalogListResponse(BaseModel):
    features: List[GrammarCatalogFeatureResponse]


class GrammarArticleResponse(BaseModel):
    title: str
    description: str
    text: str

