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
    AUDIO_MIME_MP3,
    delete_message_audio,
    message_audio_bytes,
    message_audio_mime,
    persist_and_stamp_message_audio,
    synthesize_assistant_audio,
    synthesize_speech_bytes,
)
from app.services.language_availability_service import assert_language_enabled
from app.services.llm_service import call_gemini_chat, transcribe_audio_with_gemini
from app.services.platform_config import (
    get_gemini_conversation_model,
    get_gemini_conversation_stt_model,
    get_gemini_conversation_temperature,
)
from app.services.prompt_service import LANGUAGE_CODE_TO_NAME
from app.utils.text_utils import iter_word_tokens

logger = logging.getLogger(__name__)

CEFR_LEVELS = ("A1", "A2", "B1", "B2", "C1", "C2")
DEFAULT_CEFR_LEVEL = "B1"
OPENER_USER = "user"
OPENER_AGENT = "agent"
OPENERS = (OPENER_USER, OPENER_AGENT)
DEFAULT_OPENER = OPENER_AGENT
HISTORY_LIMIT = 20
TITLE_MAX_LEN = 60
ROLE_USER = "user"
ROLE_ASSISTANT = "assistant"
MODALITY_TEXT = "text"
MODALITY_VOICE = "voice"
CHAT_MAX_OUTPUT_TOKENS = 512
KICKOFF_USER_TEXT = (
    "Open the conversation now. Invent one original, concrete topic that fits this "
    "learner's level — a small scene, a choice, a curious detail. Do not greet. "
    "Do not ask how they are. Ask one engaging question about that topic. "
    "Keep it to 1–3 short spoken sentences."
)
TOPIC_MAX_LEN = 120
CONTEXT_MAX_LEN = 2000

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

_AUDIO_FILENAME_MIME = {
    ".wav": "audio/wav",
    ".wave": "audio/wav",
    ".m4a": "audio/mp4",
    ".mp4": "audio/mp4",
    ".aac": "audio/aac",
    ".mp3": "audio/mpeg",
    ".webm": "audio/webm",
    ".ogg": "audio/ogg",
    ".flac": "audio/flac",
}


def resolve_audio_mime(content_type: Optional[str], filename: Optional[str] = None) -> str:
    raw = (content_type or "").split(";")[0].strip().lower()
    if raw in _AUDIO_MIME_ALIASES:
        return _AUDIO_MIME_ALIASES[raw]
    name = (filename or "").lower()
    for suffix, mime in _AUDIO_FILENAME_MIME.items():
        if name.endswith(suffix):
            return mime
    return "audio/mp4"


def _utcnow() -> datetime:
    return datetime.utcnow()


def _normalize_modality(raw: Optional[str]) -> str:
    value = (raw or MODALITY_TEXT).strip().lower()
    if value not in {MODALITY_TEXT, MODALITY_VOICE}:
        raise ValidationError("modality must be 'text' or 'voice'")
    return value


def _normalize_cefr(raw: Optional[str]) -> str:
    value = (raw or DEFAULT_CEFR_LEVEL).strip().upper()
    if value not in CEFR_LEVELS:
        raise ValidationError("cefr_level must be A1, A2, B1, B2, C1, or C2")
    return value


def _normalize_opener(raw: Optional[str]) -> str:
    value = (raw or DEFAULT_OPENER).strip().lower()
    if value not in OPENERS:
        raise ValidationError("opener must be 'user' or 'agent'")
    return value


def _language_name(code: str) -> str:
    return LANGUAGE_CODE_TO_NAME.get(code, code.upper())


def _title_from_text(text: str) -> str:
    compact = " ".join((text or "").split())
    if len(compact) <= TITLE_MAX_LEN:
        return compact
    return compact[: TITLE_MAX_LEN - 1].rstrip() + "…"


def _optional_text(raw: Optional[str]) -> Optional[str]:
    if raw is None:
        return None
    value = " ".join(str(raw).split())
    return value or None


_CEFR_WORD_GRAMMAR = {
    "A1": (
        "CEFR A1: very easy everyday words and the simplest present-tense grammar."
    ),
    "A2": (
        "CEFR A2: simple familiar words and short, basic grammar "
        "(present and simple past)."
    ),
    "B1": "CEFR B1: everyday words and straightforward grammar, not advanced.",
    "B2": (
        "CEFR B2: natural conversational words and varied but spoken grammar."
    ),
    "C1": "CEFR C1: precise, varied words and complex natural grammar.",
    "C2": "CEFR C2: native-like words and grammar.",
}


def _cefr_word_grammar_brief(cefr_level: str) -> str:
    return _CEFR_WORD_GRAMMAR.get(cefr_level, _CEFR_WORD_GRAMMAR[DEFAULT_CEFR_LEVEL])


def kickoff_user_text(
    topic: Optional[str] = None,
    context: Optional[str] = None,
    *,
    cefr_level: str = DEFAULT_CEFR_LEVEL,
) -> str:
    """Build the hidden user turn that asks the partner to open the chat."""
    topic_clean = _optional_text(topic)
    context_clean = _optional_text(context)
    level_note = (
        f"Match this difficulty: {_cefr_word_grammar_brief(cefr_level)} "
        "Keep words and grammar at that level."
    )
    if topic_clean and context_clean:
        return (
            f"Open the conversation about this topic: {topic_clean}. "
            "Background for you (do not read this aloud as a lecture): "
            f"{context_clean} {level_note} Do not greet. Do not ask how they are. "
            "Ask one engaging question about that topic. "
            "Keep it to 1–3 short spoken sentences."
        )
    if topic_clean:
        return (
            f"Open the conversation about this topic: {topic_clean}. "
            f"{level_note} Do not greet. Do not ask how they are. Ask one engaging "
            "question about that topic. Keep it to 1–3 short spoken sentences."
        )
    return f"{KICKOFF_USER_TEXT} {level_note}"


_CEFR_GUIDANCE = {
    "A1": (
        "The learner is CEFR A1 (complete beginner). "
        "Words: only the most common everyday vocabulary; never rare, abstract, "
        "or idiomatic words. "
        "Grammar: present tense only; very short sentences of about 3–8 words; "
        "one idea per sentence; simple what/who/where or yes/no questions. "
        "Maximum 2 short sentences per turn."
    ),
    "A2": (
        "The learner is CEFR A2 (elementary). "
        "Words: simple familiar everyday vocabulary (home, food, weather, family); "
        "avoid specialised terms. "
        "Grammar: short, clear sentences; present and simple past are fine; "
        "no complex clauses. Maximum 2 sentences per turn."
    ),
    "B1": (
        "The learner is CEFR B1 (intermediate). "
        "Words: natural everyday language, not advanced or literary. "
        "Grammar: connected sentences are fine; keep structures straightforward. "
        "Ask a specific interesting question or share a small anecdote. "
        "1–3 short sentences per turn."
    ),
    "B2": (
        "The learner is CEFR B2 (upper-intermediate). "
        "Words: fluent conversational vocabulary a confident learner would use, "
        "including some nuance and opinion. "
        "Grammar: varied sentence structures are fine; still keep turns spoken, "
        "not essay-like. 2–3 sentences per turn."
    ),
    "C1": (
        "The learner is CEFR C1 (advanced). "
        "Words: fluent, varied, and precise vocabulary; occasional natural idiom "
        "is fine. "
        "Grammar: complex but natural spoken structures; assume high proficiency. "
        "2–3 sentences per turn."
    ),
    "C2": (
        "The learner is CEFR C2 (mastery). "
        "Words: fully fluent and native-like, with rich vocabulary, subtle humour, "
        "and natural rhythm. "
        "Grammar: native-like complexity is fine. Still 2–4 sentences so the chat "
        "stays interactive. Do not lecture or write an essay."
    ),
}


def _partner_system_instruction(language_code: str, cefr_level: str) -> str:
    name = _language_name(language_code)
    guidance = _CEFR_GUIDANCE.get(cefr_level, _CEFR_GUIDANCE[DEFAULT_CEFR_LEVEL])
    return (
        f"You are a friendly conversation partner helping the user practise {name}. "
        f"{guidance} Speak only {name}. Match the learner's CEFR {cefr_level} strictly: "
        "A1 must feel really easy; C2 must feel fully fluent. Keep every reply to "
        "1–3 short spoken sentences so it is easy to hear and answer. If you open "
        "the conversation, pick an original topic at this level — never a generic hello. "
        "Do not correct grammar or vocabulary. If the learner hesitates, repeats, or "
        "self-corrects, reply to their meaning and do not mimic or remark on those "
        "disfluencies. Do not switch languages. Do not mention that you are an AI or CEFR."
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
    *,
    kickoff: Optional[str] = None,
) -> str:
    messages = list(history)
    if not messages:
        messages = [{"role": ROLE_USER, "text": kickoff or KICKOFF_USER_TEXT}]
    try:
        text, usage = call_gemini_chat(
            messages,
            _partner_system_instruction(language_code, cefr_level),
            model_name=get_gemini_conversation_model(),
            temperature=get_gemini_conversation_temperature(),
            max_output_tokens=CHAT_MAX_OUTPUT_TOKENS,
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


def _maybe_tts_bytes(message: AiMessage, language_code: str, modality: str) -> Optional[bytes]:
    if modality != MODALITY_VOICE:
        return None
    return synthesize_speech_bytes(message.text or "", language_code)


def _schedule_persist_audio(message: AiMessage, audio_bytes: Optional[bytes]) -> None:
    if not audio_bytes or message.id is None:
        return
    persist_and_stamp_message_audio(message.id, audio_bytes, AUDIO_MIME_MP3)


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
    cefr_level: Optional[str] = None,
    opener: Optional[str] = None,
    topic: Optional[str] = None,
    context: Optional[str] = None,
) -> tuple[AiConversation, Optional[bytes]]:
    code = assert_language_enabled(session, language_code, field="language_code")
    modality_norm = _normalize_modality(modality)
    level = _normalize_cefr(cefr_level)
    opener_norm = _normalize_opener(opener)
    topic_clean = _optional_text(topic)
    context_clean = _optional_text(context)
    if topic_clean and len(topic_clean) > TOPIC_MAX_LEN:
        raise ValidationError(f"topic must be at most {TOPIC_MAX_LEN} characters")
    if context_clean and len(context_clean) > CONTEXT_MAX_LEN:
        raise ValidationError(f"context must be at most {CONTEXT_MAX_LEN} characters")
    if modality_norm == MODALITY_VOICE and not language_has_tts_support(code):
        # Still allow voice: STT may work; TTS is best-effort.
        logger.info("Starting voice chat without TTS support for %s", code)

    now = _utcnow()
    seeded_title = _title_from_text(topic_clean) if topic_clean else None
    conversation = AiConversation(
        user_id=user.id,
        language_code=code,
        cefr_level=level,
        title=seeded_title,
        created_at=now,
        updated_at=now,
    )
    session.add(conversation)
    session.flush()

    if opener_norm == OPENER_USER:
        session.commit()
        session.refresh(conversation)
        return conversation, None

    assistant_text = _generate_assistant_text(
        code,
        level,
        [],
        kickoff=kickoff_user_text(
            topic_clean, context_clean, cefr_level=level
        ),
    )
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
    opener_audio = _maybe_tts_bytes(message, code, modality_norm)
    conversation.title = seeded_title or _title_from_text(assistant_text)
    conversation.updated_at = _utcnow()
    session.add(conversation)
    session.commit()
    session.refresh(conversation)
    return conversation, opener_audio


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
    from app.services.cefr_progress_service.xp_store import ensure_xp_initialized

    ensure_xp_initialized(
        session,
        user_id=int(conversation.user_id),
        language_code=str(conversation.language_code or ""),
    )
    user_msg = AiMessage(
        conversation_id=conversation.id,
        role=ROLE_USER,
        text=text,
        modality=modality_norm,
        seq=_next_seq(existing),
        word_count=sum(1 for _ in iter_word_tokens(text)),
        created_at=_utcnow(),
    )
    session.add(user_msg)
    if not conversation.title:
        conversation.title = _title_from_text(text)
    conversation.updated_at = _utcnow()
    session.add(conversation)
    session.flush()
    from app.services.cefr_progress_service.awards import award_communication_words_xp
    from app.services.cefr_progress_service.queries import credited_communication_words

    award_communication_words_xp(
        session,
        user_id=int(conversation.user_id),
        language_code=str(conversation.language_code or ""),
        word_count=credited_communication_words(
            user_msg.word_count, user_msg.correct_word_count
        ),
    )
    return user_msg


def _persist_assistant_reply(
    session: Session,
    conversation: AiConversation,
    *,
    modality: str,
    attach_tts: bool = True,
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
    if attach_tts:
        audio = _maybe_tts_bytes(
            assistant_msg, conversation.language_code, modality_norm
        )
        if audio:
            _schedule_persist_audio(assistant_msg, audio)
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
    filename: Optional[str] = None,
) -> tuple[AiConversation, AiMessage]:
    conversation = _require_owned_conversation(session, conversation_id, user.id)
    if not audio_bytes or len(audio_bytes) < 1500:
        raise ValidationError("I could not hear anything. Try speaking again.")
    mime = resolve_audio_mime(mime_type, filename)
    language_name = _language_name(conversation.language_code)
    try:
        transcript = transcribe_audio_with_gemini(
            audio_bytes,
            mime_type=mime,
            language_name=language_name,
            model_name=get_gemini_conversation_stt_model(),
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
) -> tuple[bytes, str]:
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
        return existing, message_audio_mime(message.id)
    if not synthesize_assistant_audio(session, message, conversation.language_code):
        raise NotFoundError("Audio not found")
    session.commit()
    stored = message_audio_bytes(message.id) if message.id is not None else None
    if not stored:
        raise NotFoundError("Audio not found")
    return stored, message_audio_mime(message.id)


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
