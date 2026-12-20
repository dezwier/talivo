from typing import List, Optional

from pydantic import BaseModel


class LanguageResponse(BaseModel):
    """Language response schema."""
    code: str
    name: str
    has_gender: bool
    has_multiple_articles: bool
    has_tts: bool
    category: str = "living"
    variant_group: Optional[str] = None

    class Config:
        from_attributes = True


class LanguagesResponse(BaseModel):
    """List of languages response schema."""
    languages: List[LanguageResponse]


class LanguageScriptResponse(BaseModel):
    """Script option for a language."""
    script_id: int
    script_code: str
    script_name: str
    learning_font_size: float = 1.2
    is_default: bool
    learning_order: int


class LanguageScriptsResponse(BaseModel):
    """List of scripts configured for a language."""
    scripts: List[LanguageScriptResponse]



class FirstLearnerResponse(BaseModel):
    """The signed-in user's languages no other user has, and whether nobody else has their pair."""
    languages: List[str]
    pair: bool
