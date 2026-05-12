from pydantic import BaseModel, Field, field_validator
from typing import Optional, List

from app.models.enums import LemmaEntryKind, LemmaGender
from app.schemas.grammar_breakdown import GrammarBreakdownResponse
from app.utils.ipa import normalize_ipa


class LemmaScriptTextRequest(BaseModel):
    """Script-specific request payload for lemma text."""
    script_code: str = Field(..., min_length=1, description="Script code")
    text: str = Field(..., min_length=1, description="Text in this script")


class LemmaScriptTextResponse(BaseModel):
    """Script-specific response payload for lemma text."""
    script_code: str
    script_name: str
    script_type: str
    is_default: bool
    learning_order: int
    text: str
    learning_font_size: float = 1.2


class LemmaWordData(BaseModel):
    """Word-specific lemma metadata."""
    pos: Optional[str] = None
    gender: Optional[LemmaGender] = None
    article: Optional[str] = None
    example_sentence: Optional[str] = None


class LemmaResponse(BaseModel):
    """Lemma response schema."""
    id: int
    concept_id: int
    language_code: str
    translation: str
    script_texts: List[LemmaScriptTextResponse] = []
    script_id: Optional[int] = None
    script_code: Optional[str] = None
    script_name: Optional[str] = None
    learning_font_size: Optional[float] = None
    language_script_count: Optional[int] = None
    user_lemma_script_id: Optional[int] = None
    description: Optional[str] = None
    ipa: Optional[str] = None
    notes: Optional[str] = None
    entry_kind: LemmaEntryKind = LemmaEntryKind.SENTENCE
    lemma_word: Optional[LemmaWordData] = None
    grammar_breakdown: Optional[GrammarBreakdownResponse] = Field(
        None,
        description="Cached grammatical breakdown in explanation_language (e.g. user native), when embedded on dictionary or lesson load.",
    )

    # Assembled in service/response layer; schema remains a pure DTO.
    audio_path: Optional[str] = None

    class Config:
        from_attributes = True

    @field_validator("ipa")
    @classmethod
    def normalize_ipa_value(cls, value: Optional[str]) -> Optional[str]:
        return normalize_ipa(value)


class LemmaGrammarTagResponse(BaseModel):
    """Grammar tag info attached to a lemma for drawer badges."""
    grammar_catalog_id: int
    title: str
    confidence_score: float
    is_primary: bool = False
    cefr: Optional[str] = None


class LemmaWithUserDataResponse(LemmaResponse):
    """Lemma response schema with grammar metadata for card/drawer rendering."""
    grammar_tags: List[LemmaGrammarTagResponse] = []

    class Config:
        from_attributes = True


class CreateLemmaRequest(BaseModel):
    """Request schema for creating a lemma (user-provided phrase for a concept + language)."""
    concept_id: int = Field(..., description="Concept ID")
    language_code: str = Field(..., min_length=1, max_length=2, description="Language code (e.g. en, nl)")
    translation: str = Field(..., min_length=1, max_length=100, description="Translation/phrase text")
    script_texts: Optional[List[LemmaScriptTextRequest]] = Field(
        None,
        description="Optional script-specific lemma texts",
    )
    ipa: Optional[str] = Field(None, max_length=100, description="IPA pronunciation")
    description: Optional[str] = Field(None, max_length=300, description="Description text")

    @field_validator("ipa")
    @classmethod
    def normalize_ipa_value(cls, value: Optional[str]) -> Optional[str]:
        return normalize_ipa(value)


class UpdateLemmaRequest(BaseModel):
    """Request schema for updating a lemma."""
    translation: Optional[str] = Field(None, min_length=1, max_length=100, description="Updated translation text")
    script_texts: Optional[List[LemmaScriptTextRequest]] = Field(
        None,
        description="Optional script-specific lemma texts",
    )
    ipa: Optional[str] = Field(None, max_length=100, description="Updated IPA pronunciation")
    description: Optional[str] = Field(None, max_length=300, description="Updated description text")

    @field_validator("ipa")
    @classmethod
    def normalize_ipa_value(cls, value: Optional[str]) -> Optional[str]:
        return normalize_ipa(value)


class GenerateAudioRequest(BaseModel):
    """Request schema for ensuring/generating lemma audio."""
    lemma_id: int = Field(..., description="The lemma ID")
    term: Optional[str] = Field(None, description="The term to generate audio for (will use default lemma_script.text if not provided)")
    description: Optional[str] = Field(None, description="Optional description for context (may help with pronunciation)")
    language_code: Optional[str] = Field(None, description="The language code for TTS (will use lemma.language_code if not provided)")
    force: bool = Field(False, description="When true, regenerate even if a file already exists")


class GenerateAudioForConceptRequest(BaseModel):
    """Request schema for generating audio for all lemmas of a concept (web process, for create flow)."""
    concept_id: int = Field(..., description="The concept ID")


class LLMLemmaData(BaseModel):
    """Pydantic model for lemma data from LLM."""
    language_code: str
    term: Optional[str] = None
    scripts: Optional[List[dict]] = None
    ipa: Optional[str] = None
    description: str
    entry_kind: LemmaEntryKind
    lemma_word: Optional[LemmaWordData] = None

    @field_validator('term')
    @classmethod
    def validate_term(cls, v):
        """Normalize optional legacy term field."""
        if v is None:
            return v
        if not v.strip():
            raise ValueError("term cannot be empty when provided")
        return v.strip()

    @field_validator('description')
    @classmethod
    def validate_description(cls, v):
        """Validate description field is not empty."""
        if not v or not v.strip():
            raise ValueError("description cannot be missing or empty")
        return v.strip()

    @field_validator("ipa")
    @classmethod
    def normalize_ipa_value(cls, value: Optional[str]) -> Optional[str]:
        return normalize_ipa(value)


class GenerateLemmaRequest(BaseModel):
    """Request schema for generating a lemma (translation)."""
    term: str = Field(..., min_length=1, description="The term to translate (can be a single word or phrase)")
    target_language: str = Field(..., min_length=1, description="Language code to translate to")
    description: Optional[str] = Field(None, description="Optional description/context for the term")
    attribution: Optional[str] = Field(None, description="Optional attribution (e.g. citation) for context")
    concept_id: Optional[int] = Field(None, description="Optional concept ID. If provided, the generated lemma will be saved as a lemma for this concept.")


class GenerateIpaFromPhraseRequest(BaseModel):
    """Request schema for IPA generation from phrase + language."""
    phrase: str = Field(..., min_length=1, max_length=100, description="Phrase text in target language")
    target_language: str = Field(..., min_length=1, description="Language code for pronunciation")


class GenerateIpaFromPhraseResponse(BaseModel):
    """Response schema for IPA generation from phrase + language."""
    ipa: str = Field(..., description="Generated IPA pronunciation for the phrase")
    token_usage: Optional[dict] = Field(None, description="Token usage information from LLM call")

    @field_validator("ipa")
    @classmethod
    def normalize_ipa_value(cls, value: str) -> str:
        normalized = normalize_ipa(value)
        if normalized is None:
            raise ValueError("ipa cannot be empty")
        return normalized


class GenerateDescriptionFromPhraseRequest(BaseModel):
    """Request schema for description generation from phrase + language."""
    phrase: str = Field(..., min_length=1, max_length=100, description="Phrase text in target language")
    target_language: str = Field(..., min_length=1, description="Language code of phrase and description output")


class GenerateDescriptionFromPhraseResponse(BaseModel):
    """Response schema for description generation from phrase + language."""
    description: str = Field(..., description="Generated learner-facing description in target language")
    token_usage: Optional[dict] = Field(None, description="Token usage information from LLM call")


class GenerateLemmaResponse(BaseModel):
    """Response schema for lemma generation."""
    id: Optional[int] = Field(None, description="The lemma ID (when saved to DB)")
    term: str = Field(..., description="The translated term in the target language")
    ipa: Optional[str] = Field(None, description="IPA pronunciation")
    description: str = Field(..., description="Description in the target language")
    entry_kind: LemmaEntryKind = Field(
        LemmaEntryKind.SENTENCE,
        description="Generated entry kind",
    )
    lemma_word: Optional[LemmaWordData] = Field(
        None,
        description="Optional word metadata when entry_kind is word",
    )
    token_usage: Optional[dict] = Field(None, description="Token usage information from LLM call")

    @field_validator("ipa")
    @classmethod
    def normalize_ipa_value(cls, value: Optional[str]) -> Optional[str]:
        return normalize_ipa(value)


class GenerateLemmasBatchRequest(BaseModel):
    """Request schema for generating multiple lemmas for the same term in different languages."""
    term: str = Field(..., min_length=1, description="The term to translate (can be a single word or phrase)")
    target_languages: List[str] = Field(..., min_items=1, description="List of language codes to translate to")
    description: Optional[str] = Field(None, description="Optional description/context for the term")
    attribution: Optional[str] = Field(None, description="Optional attribution (e.g. citation) for context")
    concept_id: Optional[int] = Field(None, description="Optional concept ID. If provided, the generated lemmas will be saved as lemmas for this concept.")
    notify_card_ready: bool = Field(
        True,
        description="If false, skip card_ready notification/push (e.g. dictionary multi-concept batch uses batch_ready only).",
    )


class GenerateLemmasBatchResponse(BaseModel):
    """Response schema for batch lemma generation."""
    lemmas: List[GenerateLemmaResponse] = Field(..., description="List of generated lemmas, one per target language")
    total_token_usage: Optional[dict] = Field(None, description="Total token usage across all generations")


class ConceptWithLemmas(BaseModel):
    """A concept with its lemmas in both native and learning languages."""
    concept_id: int = Field(..., description="The concept ID")
    learning_lemma: LemmaResponse = Field(..., description="Lemma in the learning language")
    native_lemma: Optional[LemmaResponse] = Field(None, description="Lemma in the native language (if available)")
    image_url: Optional[str] = Field(None, description="URL of the concept's image")
    leitner_bin: Optional[int] = Field(None, description="Leitner bin for this concept (learned cards only). Used to decide exercise type in review lessons.")


class NewCardsResponse(BaseModel):
    """Response schema for new cards endpoint."""
    concepts: List[ConceptWithLemmas] = Field(..., description="List of concepts with both native and learning language lemmas")
    native_language: str = Field(..., description="The user's native language code")
    total_concepts_count: int = Field(..., description="Total number of concepts visible to the user")
    filtered_concepts_count: int = Field(..., description="Number of concepts after applying dictionary filters")
    concepts_with_both_languages_count: int = Field(..., description="Number of concepts with lemmas in both native and learning languages")
    concepts_without_cards_count: int = Field(..., description="Number of concepts without user lemma-script rows for user in learning language", alias="concepts_without_cards_count")
    due_concept_ids: Optional[List[int]] = Field(None, description="List of concept IDs that are due for review. Only included for learned cards.")
    due_cards_count: int = Field(0, description="Total number of due cards available (before limiting by max_n). Only meaningful for learned cards.")
    effective_card_mode: Optional[str] = Field(None, description="When request used card_mode=auto: 'learned' or 'new' depending on what was returned.")


class GenerateLemmaJobResponse(BaseModel):
    """Response schema for immediate lemma generation job creation."""
    job_id: str = Field(..., description="Unique job ID for tracking the generation task")
    status: str = Field(..., description="Current job status (pending, processing, completed, failed)")
    message: str = Field(..., description="Human-readable message about the job")


class JobStatusResponse(BaseModel):
    """Response schema for job status check."""
    job_id: str = Field(..., description="Unique job ID")
    status: str = Field(..., description="Current job status (pending, processing, completed, failed)")
    term: str = Field(..., description="The term being generated")
    target_language: str = Field(..., description="Target language code")
    created_at: str = Field(..., description="ISO timestamp when job was created")
    started_at: Optional[str] = Field(None, description="ISO timestamp when job started processing")
    completed_at: Optional[str] = Field(None, description="ISO timestamp when job completed")
    result: Optional[GenerateLemmaResponse] = Field(None, description="Generated lemma result (only present when status is completed)")
    error: Optional[str] = Field(None, description="Error message (only present when status is failed)")


class BatchJobStatusRequest(BaseModel):
    """Request schema for checking multiple job statuses."""
    job_ids: List[str] = Field(..., min_items=1, description="List of job IDs to check")


class BatchJobStatusResponse(BaseModel):
    """Response schema for batch job status check."""
    jobs: List[JobStatusResponse] = Field(..., description="List of job statuses")

