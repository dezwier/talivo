"""Chat partner: start and continue conversations at a stored CEFR level."""
from __future__ import annotations

import logging
from datetime import datetime
from typing import Optional

from sqlmodel import Session, col, select

from app.core.exceptions import NotFoundError, ValidationError
from app.models.models import AiConversation, AiMessage, User
from app.services.audio_service import language_has_tts_support
from app.services.conversation_service.audio_store import (
    delete_message_audio,
    message_audio_bytes,
    synthesize_assistant_audio,
)
from app.services.language_availability_service import assert_language_enabled
from app.services.llm_service import call_gemini_chat, transcribe_audio_with_gemini
from app.services.platform_config import (
    get_gemini_conversation_model,
    get_gemini_conversation_temperature,
)
from app.services.prompt_service import LANGUAGE_CODE_TO_NAME

logger = logging.getLogger(__name__)

DEFAULT_CEFR_LEVEL = "B1"
HISTORY_LIMIT = 20
TITLE_MAX_LEN = 60
ROLE_USER = "user"
ROLE_ASSISTANT = "assistant"
MODALITY_TEXT = "text"
MODALITY_VOICE = "voice"
KICKOFF_USER_TEXT = "Begin the conversation now."

_AUDIO_MIME_ALIASES = {
    "audio/mp4": "audio/mp4",
    "audio/m4a": "audio/mp4",
    "audio/x-m4a": "audio/mp4",
    "audio/aac": "audio/aac",
    "audio/mpeg": "audio/mpeg",
    "audio/mp3": "audio/mpeg",
    "audio/wav": "audio/wav",
    "audio/x-wav": "audio/wav",
    "audio/webm": "audio/webm",
    "audio/ogg": "audio/ogg",
    "audio/flac": "audio/flac",
}


def _utcnow() -> datetime:
    return datetime.utcnow()


def _normalize_modality(raw: Optional[str]) -> str:
    value = (raw or MODALITY_TEXT).strip().lower()
    if value not in {MODALITY_TEXT, MODALITY_VOICE}:
        raise ValidationError("modality must be 'text' or 'voice'")
    return value


def _language_name(code: str) -> str:
    return LANGUAGE_CODE_TO_NAME.get(code, code.upper())


def _title_from_text(text: str) -> str:
    compact = " ".join((text or "").split())
    if len(compact) <= TITLE_MAX_LEN:
        return compact
    return compact[: TITLE_MAX_LEN - 1].rstrip() + "…"


def _partner_system_instruction(language_code: str, cefr_level: str) -> str:
    name = _language_name(language_code)
    return (
        f"You are a friendly conversation partner helping the user practise {name} "
        f"at CEFR {cefr_level}. Speak only {name}. Keep each turn to 1–3 short "
        "sentences. Ask a specific, interesting everyday question or share a small "
        "anecdote the learner can answer. Do not correct grammar or vocabulary. "
        "Do not switch languages. Do not mention that you are an AI."
    )


def _history_for_llm(messages: list[AiMessage]) -> list[dict[str, str]]:
    window = messages[-HISTORY_LIMIT:]
    return [{"role": m.role, "text": m.text} for m in window if (m.text or "").strip()]


def _next_seq(messages: list[AiMessage]) -> int:
    if not messages:
        return 1
    return max(m.seq for m in messages) + 1


def ordered_messages(session: Session, conversation_id: int) -> list[AiMessage]:
    return list(
        session.exec(
            select(AiMessage)
            .where(AiMessage.conversation_id == conversation_id)
            .order_by(col(AiMessage.seq).asc())
        ).all()
    )


def _generate_assistant_text(
    language_code: str,
    cefr_level: str,
    history: list[dict[str, str]],
) -> str:
    messages = list(history)
    if not messages:
        messages = [{"role": ROLE_USER, "text": KICKOFF_USER_TEXT}]
    try:
        text, usage = call_gemini_chat(
            messages,
            _partner_system_instruction(language_code, cefr_level),
            model_name=get_gemini_conversation_model(),
            temperature=get_gemini_conversation_temperature(),
            max_output_tokens=512,
        )
    except Exception as exc:
        logger.exception("Chat Gemini call failed")
        raise ValidationError("The conversation partner is unavailable right now.") from exc
    logger.info(
        "Chat Gemini usage language=%s cost_usd=%s tokens=%s",
        language_code,
        (usage or {}).get("cost_usd"),
        (usage or {}).get("total_tokens"),
    )
    cleaned = (text or "").strip()
    if not cleaned:
        raise ValidationError("The conversation partner returned an empty reply.")
    return cleaned


def _maybe_tts(session: Session, message: AiMessage, language_code: str, modality: str) -> None:
    if modality != MODALITY_VOICE:
        return
    synthesize_assistant_audio(session, message, language_code)


def _require_owned_conversation(
    session: Session, conversation_id: int, user_id: int
) -> AiConversation:
    conversation = session.get(AiConversation, conversation_id)
    if conversation is None or conversation.user_id != user_id:
        raise NotFoundError("Conversation not found")
    return conversation


def create_conversation(
    session: Session,
    user: User,
    *,
    language_code: str,
    modality: str,
) -> AiConversation:
    code = assert_language_enabled(session, language_code, field="language_code")
    modality_norm = _normalize_modality(modality)
    if modality_norm == MODALITY_VOICE and not language_has_tts_support(code):
        # Still allow voice: STT may work; TTS is best-effort.
        logger.info("Starting voice chat without TTS support for %s", code)

    now = _utcnow()
    conversation = AiConversation(
        user_id=user.id,
        language_code=code,
        cefr_level=DEFAULT_CEFR_LEVEL,
        created_at=now,
        updated_at=now,
    )
    session.add(conversation)
    session.flush()

    assistant_text = _generate_assistant_text(code, DEFAULT_CEFR_LEVEL, [])
    message = AiMessage(
        conversation_id=conversation.id,
        role=ROLE_ASSISTANT,
        text=assistant_text,
        modality=modality_norm,
        seq=1,
        created_at=now,
    )
    session.add(message)
    session.flush()
    _maybe_tts(session, message, code, modality_norm)
    conversation.title = _title_from_text(assistant_text)
    conversation.updated_at = _utcnow()
    session.add(conversation)
    session.commit()
    session.refresh(conversation)
    return conversation


def list_conversations(
    session: Session, user_id: int, language_code: str
) -> list[AiConversation]:
    code = language_code.strip().lower()
    return list(
        session.exec(
            select(AiConversation)
            .where(
                AiConversation.user_id == user_id,
                AiConversation.language_code == code,
            )
            .order_by(col(AiConversation.updated_at).desc())
        ).all()
    )


def get_conversation_for_user(
    session: Session, conversation_id: int, user_id: int
) -> AiConversation:
    return _require_owned_conversation(session, conversation_id, user_id)


def _persist_user_message(
    session: Session,
    conversation: AiConversation,
    *,
    user_text: str,
    modality: str,
) -> AiMessage:
    text = (user_text or "").strip()
    if not text:
        raise ValidationError("Message text is required")
    modality_norm = _normalize_modality(modality)
    existing = ordered_messages(session, conversation.id)
    user_msg = AiMessage(
        conversation_id=conversation.id,
        role=ROLE_USER,
        text=text,
        modality=modality_norm,
        seq=_next_seq(existing),
        created_at=_utcnow(),
    )
    session.add(user_msg)
    conversation.updated_at = _utcnow()
    session.add(conversation)
    session.flush()
    return user_msg


def _persist_assistant_reply(
    session: Session,
    conversation: AiConversation,
    *,
    modality: str,
) -> AiMessage:
    modality_norm = _normalize_modality(modality)
    existing = ordered_messages(session, conversation.id)
    if not existing or existing[-1].role != ROLE_USER:
        raise ValidationError("No user message to reply to")
    history = _history_for_llm(existing)
    assistant_text = _generate_assistant_text(
        conversation.language_code, conversation.cefr_level, history
    )
    assistant_msg = AiMessage(
        conversation_id=conversation.id,
        role=ROLE_ASSISTANT,
        text=assistant_text,
        modality=modality_norm,
        seq=_next_seq(existing),
        created_at=_utcnow(),
    )
    session.add(assistant_msg)
    session.flush()
    _maybe_tts(session, assistant_msg, conversation.language_code, modality_norm)
    if not conversation.title:
        conversation.title = _title_from_text(assistant_text)
    conversation.updated_at = _utcnow()
    session.add(conversation)
    return assistant_msg


def _append_turn(
    session: Session,
    conversation: AiConversation,
    *,
    user_text: str,
    modality: str,
) -> tuple[AiMessage, AiMessage]:
    user_msg = _persist_user_message(
        session, conversation, user_text=user_text, modality=modality
    )
    assistant_msg = _persist_assistant_reply(
        session, conversation, modality=modality
    )
    session.commit()
    session.refresh(user_msg)
    session.refresh(assistant_msg)
    return user_msg, assistant_msg


def add_text_message(
    session: Session,
    user: User,
    conversation_id: int,
    *,
    text: str,
    modality: str = MODALITY_TEXT,
) -> tuple[AiConversation, AiMessage, AiMessage]:
    conversation = _require_owned_conversation(session, conversation_id, user.id)
    user_msg, assistant_msg = _append_turn(
        session, conversation, user_text=text, modality=modality
    )
    return conversation, user_msg, assistant_msg


def add_audio_transcript(
    session: Session,
    user: User,
    conversation_id: int,
    *,
    audio_bytes: bytes,
    mime_type: str,
) -> tuple[AiConversation, AiMessage]:
    conversation = _require_owned_conversation(session, conversation_id, user.id)
    if not audio_bytes or len(audio_bytes) < 1500:
        raise ValidationError("I could not hear anything. Try speaking again.")
    mime = _AUDIO_MIME_ALIASES.get((mime_type or "").split(";")[0].strip().lower(), "")
    if not mime:
        mime = "audio/mp4"
    language_name = _language_name(conversation.language_code)
    try:
        transcript = transcribe_audio_with_gemini(
            audio_bytes,
            mime_type=mime,
            language_name=language_name,
            model_name=get_gemini_conversation_model(),
        )
    except Exception as exc:
        logger.exception("Chat STT failed")
        raise ValidationError("Could not transcribe the recording.") from exc
    transcript = (transcript or "").strip()
    if not transcript:
        raise ValidationError("I could not hear anything. Try speaking again.")
    user_msg = _persist_user_message(
        session,
        conversation,
        user_text=transcript,
        modality=MODALITY_VOICE,
    )
    session.commit()
    session.refresh(user_msg)
    return conversation, user_msg


def add_assistant_reply(
    session: Session,
    user: User,
    conversation_id: int,
    *,
    modality: Optional[str] = None,
) -> tuple[AiConversation, AiMessage]:
    conversation = _require_owned_conversation(session, conversation_id, user.id)
    existing = ordered_messages(session, conversation.id)
    if not existing or existing[-1].role != ROLE_USER:
        raise ValidationError("No user message to reply to")
    modality_norm = _normalize_modality(modality or existing[-1].modality)
    assistant_msg = _persist_assistant_reply(
        session, conversation, modality=modality_norm
    )
    session.commit()
    session.refresh(assistant_msg)
    return conversation, assistant_msg


def add_audio_message(
    session: Session,
    user: User,
    conversation_id: int,
    *,
    audio_bytes: bytes,
    mime_type: str,
) -> tuple[AiConversation, AiMessage]:
    return add_audio_transcript(
        session,
        user,
        conversation_id,
        audio_bytes=audio_bytes,
        mime_type=mime_type,
    )


def get_message_audio_bytes(
    session: Session, user_id: int, conversation_id: int, message_id: int
) -> bytes:
    conversation = _require_owned_conversation(session, conversation_id, user_id)
    message = session.get(AiMessage, message_id)
    if (
        message is None
        or message.conversation_id != conversation.id
        or message.role != ROLE_ASSISTANT
    ):
        raise NotFoundError("Audio not found")
    existing = message_audio_bytes(message.id) if message.id is not None else None
    if existing:
        return existing
    if not synthesize_assistant_audio(session, message, conversation.language_code):
        raise NotFoundError("Audio not found")
    session.commit()
    stored = message_audio_bytes(message.id) if message.id is not None else None
    if not stored:
        raise NotFoundError("Audio not found")
    return stored


def delete_conversations_for_user(session: Session, user_id: int) -> None:
    conversations = session.exec(
        select(AiConversation).where(AiConversation.user_id == user_id)
    ).all()
    for conversation in conversations:
        messages = session.exec(
            select(AiMessage).where(AiMessage.conversation_id == conversation.id)
        ).all()
        for message in messages:
            if message.id is not None:
                delete_message_audio(message.id)
            session.delete(message)
        session.delete(conversation)
    session.flush()
