"""Schemas for AI conversations."""
from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field


class ConversationCreateRequest(BaseModel):
    language_code: str = Field(..., min_length=2, max_length=2)
    modality: Literal["text", "voice"] = "text"
    cefr_level: Literal["A1", "A2", "B1", "B2", "C1", "C2"] = "B1"
    opener: Literal["user", "agent"] = "agent"
    topic: Optional[str] = Field(None, max_length=120)
    context: Optional[str] = Field(None, max_length=2000)


class MessageCreateRequest(BaseModel):
    text: str = Field(..., min_length=1)
    modality: Literal["text", "voice"] = "text"


class ReplyRequest(BaseModel):
    modality: Optional[Literal["text", "voice"]] = None


class AiMessageResponse(BaseModel):
    id: int
    role: str
    text: str
    modality: str
    seq: int
    created_at: datetime
    has_audio: bool
    audio_base64: Optional[str] = None
    audio_mime: Optional[str] = None


class AiConversationSummaryResponse(BaseModel):
    id: int
    language_code: str
    cefr_level: str
    title: Optional[str] = None
    created_at: datetime
    updated_at: datetime
    preview: Optional[str] = None


class AiConversationListResponse(BaseModel):
    items: list[AiConversationSummaryResponse]


class AiConversationDetailResponse(BaseModel):
    id: int
    language_code: str
    cefr_level: str
    title: Optional[str] = None
    created_at: datetime
    updated_at: datetime
    messages: list[AiMessageResponse]


class MessageTurnResponse(BaseModel):
    conversation: AiConversationDetailResponse
    user_message: AiMessageResponse
    assistant_message: AiMessageResponse


class UserMessageResponse(BaseModel):
    conversation: AiConversationDetailResponse
    user_message: AiMessageResponse


class AssistantMessageResponse(BaseModel):
    conversation: AiConversationDetailResponse
    assistant_message: AiMessageResponse
