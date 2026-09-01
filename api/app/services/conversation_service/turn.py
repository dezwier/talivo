"""One-shot and streamed Talks voice turns (STT → LLM → TTS, or Live)."""
from __future__ import annotations

import base64
import logging
from collections.abc import Callable, Iterator
from typing import Any, Optional

from sqlmodel import Session

from app.core.database import engine
from app.core.exceptions import ValidationError
from app.models.models import AiConversation, AiMessage, User
from app.services.conversation_service.audio_store import (
    AUDIO_MIME_MP3,
    AUDIO_MIME_WAV,
    persist_and_stamp_message_audio,
    synthesize_speech_bytes,
)
from app.services.conversation_service.live import try_live_voice_turn
from app.services.conversation_service.sentences import take_complete_sentences
from app.services.conversation_service.service import (
    CHAT_MAX_OUTPUT_TOKENS,
    MODALITY_VOICE,
    ROLE_ASSISTANT,
    _generate_assistant_text,
    _history_for_llm,
    _language_name,
    _partner_system_instruction,
    _persist_assistant_reply,
    _persist_user_message,
    _require_owned_conversation,
    ordered_messages,
    resolve_audio_mime,
)
from app.services.llm_service import stream_gemini_chat, transcribe_audio_with_gemini
from app.services.platform_config import (
    get_gemini_conversation_model,
    get_gemini_conversation_stt_model,
    get_gemini_conversation_temperature,
)

logger = logging.getLogger(__name__)

PersistAudio = Callable[[int, bytes, str], None]


def _message_event(message: AiMessage, *, has_audio: bool = False) -> dict[str, Any]:
    created = message.created_at.isoformat() if message.created_at else None
    return {
        "id": message.id,
        "role": message.role,
        "text": message.text,
        "modality": message.modality,
        "seq": message.seq,
        "created_at": created,
        "has_audio": has_audio,
    }


def _conversation_event(conversation: AiConversation) -> dict[str, Any]:
    return {
        "id": conversation.id,
        "language_code": conversation.language_code,
        "cefr_level": conversation.cefr_level,
        "title": conversation.title,
        "created_at": conversation.created_at.isoformat() if conversation.created_at else None,
        "updated_at": conversation.updated_at.isoformat() if conversation.updated_at else None,
    }


def _b64(audio: Optional[bytes]) -> Optional[str]:
    if not audio:
        return None
    return base64.standard_b64encode(audio).decode("ascii")


def _transcribe_clip(
    conversation: AiConversation,
    audio_bytes: bytes,
    mime_type: str,
    filename: Optional[str],
) -> str:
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
    return transcript


def _stream_sentence_tts(
    *,
    language_code: str,
    cefr_level: str,
    history: list[dict[str, str]],
) -> Iterator[tuple[str, Optional[bytes]]]:
    """Yield (sentence, mp3_or_none) as the LLM streams."""
    instruction = _partner_system_instruction(language_code, cefr_level)
    buffer = ""
    try:
        deltas = stream_gemini_chat(
            history,
            instruction,
            model_name=get_gemini_conversation_model(),
            temperature=get_gemini_conversation_temperature(),
            max_output_tokens=CHAT_MAX_OUTPUT_TOKENS,
        )
    except Exception as exc:
        logger.exception("Chat Gemini stream failed")
        raise ValidationError("The conversation partner is unavailable right now.") from exc
    for delta in deltas:
        buffer += delta
        complete, buffer = take_complete_sentences(buffer)
        for sentence in complete:
            yield sentence, synthesize_speech_bytes(sentence, language_code)
    leftover = (buffer or "").strip()
    if leftover:
        yield leftover, synthesize_speech_bytes(leftover, language_code)


def iter_audio_turn_events(
    *,
    user: User,
    conversation_id: int,
    audio_bytes: bytes,
    mime_type: str,
    filename: Optional[str] = None,
    persist_audio: Optional[PersistAudio] = None,
) -> Iterator[dict[str, Any]]:
    """NDJSON events: transcript, audio_chunk, done (or error). Uses its own DB session."""
    persist = persist_audio or persist_and_stamp_message_audio
    with Session(engine) as session:
        conversation = _require_owned_conversation(session, conversation_id, user.id)
        existing = ordered_messages(session, conversation.id)
        history_before = _history_for_llm(existing)
        mime = resolve_audio_mime(mime_type, filename)
        live = try_live_voice_turn(
            audio_bytes=audio_bytes,
            mime_type=mime,
            system_instruction=_partner_system_instruction(
                conversation.language_code, conversation.cefr_level
            ),
            history=history_before,
            language_code=conversation.language_code,
        )
        if live is not None:
            user_msg = _persist_user_message(
                session,
                conversation,
                user_text=live.user_transcript,
                modality=MODALITY_VOICE,
            )
            assistant_msg = AiMessage(
                conversation_id=conversation.id,
                role=ROLE_ASSISTANT,
                text=live.assistant_text,
                modality=MODALITY_VOICE,
                seq=user_msg.seq + 1,
                created_at=user_msg.created_at,
            )
            from app.services.conversation_service.service import (
                _title_from_text,
                _utcnow,
            )

            session.add(assistant_msg)
            if not conversation.title:
                conversation.title = _title_from_text(live.assistant_text)
            conversation.updated_at = _utcnow()
            session.add(conversation)
            session.commit()
            session.refresh(user_msg)
            session.refresh(assistant_msg)
            session.refresh(conversation)
            persist(assistant_msg.id, live.audio_wav, AUDIO_MIME_WAV)
            yield {
                "type": "transcript",
                "text": live.user_transcript,
                "user_message": _message_event(user_msg),
                "conversation": _conversation_event(conversation),
            }
            yield {
                "type": "audio_chunk",
                "index": 0,
                "audio_base64": _b64(live.audio_wav),
                "audio_mime": AUDIO_MIME_WAV,
            }
            yield {
                "type": "done",
                "user_message": _message_event(user_msg),
                "assistant_message": _message_event(assistant_msg, has_audio=True),
                "conversation": _conversation_event(conversation),
                "audio_base64": _b64(live.audio_wav),
                "audio_mime": AUDIO_MIME_WAV,
            }
            return

        transcript = _transcribe_clip(conversation, audio_bytes, mime_type, filename)
        user_msg = _persist_user_message(
            session,
            conversation,
            user_text=transcript,
            modality=MODALITY_VOICE,
        )
        session.commit()
        session.refresh(user_msg)
        session.refresh(conversation)
        yield {
            "type": "transcript",
            "text": transcript,
            "user_message": _message_event(user_msg),
            "conversation": _conversation_event(conversation),
        }

        existing = ordered_messages(session, conversation.id)
        history = _history_for_llm(existing)
        sentences: list[str] = []
        audio_chunks: list[bytes] = []
        chunk_index = 0
        try:
            for sentence, mp3 in _stream_sentence_tts(
                language_code=conversation.language_code,
                cefr_level=conversation.cefr_level,
                history=history,
            ):
                sentences.append(sentence)
                if mp3:
                    audio_chunks.append(mp3)
                    yield {
                        "type": "audio_chunk",
                        "index": chunk_index,
                        "audio_base64": _b64(mp3),
                        "audio_mime": AUDIO_MIME_MP3,
                    }
                    chunk_index += 1
        except ValidationError:
            raise
        except Exception as exc:
            logger.exception("Chat streamed TTS failed")
            raise ValidationError("The conversation partner is unavailable right now.") from exc

        assistant_text = " ".join(sentences).strip()
        if not assistant_text:
            assistant_text = _generate_assistant_text(
                conversation.language_code,
                conversation.cefr_level,
                history,
            )
            mp3 = synthesize_speech_bytes(assistant_text, conversation.language_code)
            if mp3:
                audio_chunks.append(mp3)
                yield {
                    "type": "audio_chunk",
                    "index": chunk_index,
                    "audio_base64": _b64(mp3),
                    "audio_mime": AUDIO_MIME_MP3,
                }

        from app.services.conversation_service.service import _next_seq, _title_from_text, _utcnow

        existing = ordered_messages(session, conversation.id)
        assistant_msg = AiMessage(
            conversation_id=conversation.id,
            role=ROLE_ASSISTANT,
            text=assistant_text,
            modality=MODALITY_VOICE,
            seq=_next_seq(existing),
            created_at=_utcnow(),
        )
        session.add(assistant_msg)
        if not conversation.title:
            conversation.title = _title_from_text(assistant_text)
        conversation.updated_at = _utcnow()
        session.add(conversation)
        session.commit()
        session.refresh(assistant_msg)
        session.refresh(conversation)
        full_audio = b"".join(audio_chunks) if audio_chunks else None
        if full_audio and assistant_msg.id is not None:
            persist(assistant_msg.id, full_audio, AUDIO_MIME_MP3)
        yield {
            "type": "done",
            "user_message": _message_event(user_msg),
            "assistant_message": _message_event(
                assistant_msg, has_audio=bool(full_audio)
            ),
            "conversation": _conversation_event(conversation),
            "audio_base64": _b64(full_audio),
            "audio_mime": AUDIO_MIME_MP3 if full_audio else None,
        }


def add_audio_turn(
    session: Session,
    user: User,
    conversation_id: int,
    *,
    audio_bytes: bytes,
    mime_type: str,
    filename: Optional[str] = None,
    persist_audio: Optional[PersistAudio] = None,
) -> tuple[AiConversation, AiMessage, AiMessage, Optional[bytes], str]:
    """Run a full voice turn without streaming. Returns assistant audio bytes."""
    persist = persist_audio or persist_and_stamp_message_audio
    conversation = _require_owned_conversation(session, conversation_id, user.id)
    existing = ordered_messages(session, conversation.id)
    history_before = _history_for_llm(existing)
    mime = resolve_audio_mime(mime_type, filename)
    live = try_live_voice_turn(
        audio_bytes=audio_bytes,
        mime_type=mime,
        system_instruction=_partner_system_instruction(
            conversation.language_code, conversation.cefr_level
        ),
        history=history_before,
        language_code=conversation.language_code,
    )
    if live is not None:
        user_msg = _persist_user_message(
            session,
            conversation,
            user_text=live.user_transcript,
            modality=MODALITY_VOICE,
        )
        from app.services.conversation_service.service import _next_seq, _title_from_text, _utcnow

        assistant_msg = AiMessage(
            conversation_id=conversation.id,
            role=ROLE_ASSISTANT,
            text=live.assistant_text,
            modality=MODALITY_VOICE,
            seq=_next_seq(ordered_messages(session, conversation.id)),
            created_at=_utcnow(),
        )
        session.add(assistant_msg)
        if not conversation.title:
            conversation.title = _title_from_text(live.assistant_text)
        conversation.updated_at = _utcnow()
        session.add(conversation)
        session.commit()
        session.refresh(user_msg)
        session.refresh(assistant_msg)
        session.refresh(conversation)
        if assistant_msg.id is not None:
            persist(assistant_msg.id, live.audio_wav, AUDIO_MIME_WAV)
        return conversation, user_msg, assistant_msg, live.audio_wav, AUDIO_MIME_WAV

    transcript = _transcribe_clip(conversation, audio_bytes, mime_type, filename)
    user_msg = _persist_user_message(
        session, conversation, user_text=transcript, modality=MODALITY_VOICE
    )
    assistant_msg = _persist_assistant_reply(
        session, conversation, modality=MODALITY_VOICE, attach_tts=False
    )
    audio = synthesize_speech_bytes(assistant_msg.text or "", conversation.language_code)
    session.commit()
    session.refresh(user_msg)
    session.refresh(assistant_msg)
    session.refresh(conversation)
    if audio and assistant_msg.id is not None:
        persist(assistant_msg.id, audio, AUDIO_MIME_MP3)
    return conversation, user_msg, assistant_msg, audio, AUDIO_MIME_MP3
