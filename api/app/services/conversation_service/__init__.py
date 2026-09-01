"""Chat conversation domain: persist threads, partner replies, optional TTS."""

from app.services.conversation_service.service import (
    add_assistant_reply,
    add_audio_transcript,
    add_text_message,
    create_conversation,
    delete_conversations_for_user,
    get_conversation_for_user,
    get_message_audio_bytes,
    list_conversations,
)
from app.services.conversation_service.turn import add_audio_turn, iter_audio_turn_events

__all__ = [
    "add_assistant_reply",
    "add_audio_transcript",
    "add_audio_turn",
    "add_text_message",
    "create_conversation",
    "delete_conversations_for_user",
    "get_conversation_for_user",
    "get_message_audio_bytes",
    "iter_audio_turn_events",
    "list_conversations",
]
