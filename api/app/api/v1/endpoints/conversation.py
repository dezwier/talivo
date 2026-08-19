"""Authenticated AI conversation partner (Chat tab). Additive routes only."""
import logging

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile, status
from fastapi.responses import Response
from sqlmodel import Session

from app.core.database import get_session
from app.core.exceptions import ValidationError
from app.core.security import get_current_user
from app.models.models import AiConversation, AiMessage, User
from app.schemas.conversation import (
    AiConversationDetailResponse,
    AiConversationListResponse,
    AiConversationSummaryResponse,
    AiMessageResponse,
    AssistantMessageResponse,
    ConversationCreateRequest,
    MessageCreateRequest,
    MessageTurnResponse,
    ReplyRequest,
    UserMessageResponse,
)
from app.services.conversation_service import (
    add_assistant_reply,
    add_audio_transcript,
    add_text_message,
    create_conversation,
    get_conversation_for_user,
    get_message_audio_bytes,
    list_conversations,
)
from app.services.conversation_service.service import ordered_messages

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/conversations", tags=["conversations"])


def _message_response(message: AiMessage) -> AiMessageResponse:
    return AiMessageResponse(
        id=message.id,
        role=message.role,
        text=message.text,
        modality=message.modality,
        seq=message.seq,
        created_at=message.created_at,
        has_audio=bool(message.audio_mtime),
    )


def _detail_response(
    session: Session, conversation: AiConversation
) -> AiConversationDetailResponse:
    messages = ordered_messages(session, conversation.id)
    return AiConversationDetailResponse(
        id=conversation.id,
        language_code=conversation.language_code,
        cefr_level=conversation.cefr_level,
        title=conversation.title,
        created_at=conversation.created_at,
        updated_at=conversation.updated_at,
        messages=[_message_response(m) for m in messages],
    )


@router.post("", response_model=AiConversationDetailResponse, status_code=status.HTTP_201_CREATED)
def start_conversation(
    body: ConversationCreateRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    try:
        conversation = create_conversation(
            session,
            current_user,
            language_code=body.language_code,
            modality=body.modality,
            cefr_level=body.cefr_level,
            opener=body.opener,
        )
    except ValueError as exc:
        raise ValidationError(str(exc)) from exc
    return _detail_response(session, conversation)


@router.get("", response_model=AiConversationListResponse)
def list_my_conversations(
    language_code: str = Query(..., min_length=2, max_length=2),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    rows = list_conversations(session, current_user.id, language_code)
    return AiConversationListResponse(
        items=[
            AiConversationSummaryResponse(
                id=row.id,
                language_code=row.language_code,
                cefr_level=row.cefr_level,
                title=row.title,
                created_at=row.created_at,
                updated_at=row.updated_at,
                preview=row.title,
            )
            for row in rows
        ]
    )


@router.get("/{conversation_id}", response_model=AiConversationDetailResponse)
def get_conversation(
    conversation_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    conversation = get_conversation_for_user(session, conversation_id, current_user.id)
    return _detail_response(session, conversation)


@router.post("/{conversation_id}/messages", response_model=MessageTurnResponse)
def post_text_message(
    conversation_id: int,
    body: MessageCreateRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    conversation, user_msg, assistant_msg = add_text_message(
        session,
        current_user,
        conversation_id,
        text=body.text,
        modality=body.modality,
    )
    return MessageTurnResponse(
        conversation=_detail_response(session, conversation),
        user_message=_message_response(user_msg),
        assistant_message=_message_response(assistant_msg),
    )


@router.post("/{conversation_id}/audio", response_model=UserMessageResponse)
async def post_audio_message(
    conversation_id: int,
    audio: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    audio_bytes = await audio.read()
    if not audio_bytes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, detail="Audio is required"
        )
    conversation, user_msg = add_audio_transcript(
        session,
        current_user,
        conversation_id,
        audio_bytes=audio_bytes,
        mime_type=audio.content_type or "",
        filename=audio.filename,
    )
    return UserMessageResponse(
        conversation=_detail_response(session, conversation),
        user_message=_message_response(user_msg),
    )


@router.post("/{conversation_id}/reply", response_model=AssistantMessageResponse)
def post_assistant_reply(
    conversation_id: int,
    body: ReplyRequest = ReplyRequest(),
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    conversation, assistant_msg = add_assistant_reply(
        session,
        current_user,
        conversation_id,
        modality=body.modality,
    )
    return AssistantMessageResponse(
        conversation=_detail_response(session, conversation),
        assistant_message=_message_response(assistant_msg),
    )


@router.get("/{conversation_id}/messages/{message_id}/audio")
def get_message_audio(
    conversation_id: int,
    message_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    audio_bytes = get_message_audio_bytes(
        session, current_user.id, conversation_id, message_id
    )
    return Response(content=audio_bytes, media_type="audio/mpeg")
