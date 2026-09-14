"""Authenticated AI conversation partner (Chat tab). Additive routes only."""
import base64
import json
import logging

from fastapi import APIRouter, BackgroundTasks, Depends, File, HTTPException, Query, Request, UploadFile, status
from fastapi.responses import Response, StreamingResponse
from sqlmodel import Session

from app.core.database import get_session
from app.core.exceptions import ValidationError
from app.core.security import get_current_admin_user, get_current_user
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
from app.services.conversation_service.audio_store import (
    AUDIO_MIME_MP3,
    persist_and_stamp_message_audio,
)
from app.services.conversation_service.service import ordered_messages
from app.services.conversation_service.turn import add_audio_turn, iter_audio_turn_events

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/conversations", tags=["conversations"])


def _b64(audio_bytes: bytes | None) -> str | None:
    if not audio_bytes:
        return None
    return base64.standard_b64encode(audio_bytes).decode("ascii")


def _message_response(
    message: AiMessage,
    *,
    audio_bytes: bytes | None = None,
    audio_mime: str | None = None,
) -> AiMessageResponse:
    encoded = _b64(audio_bytes)
    return AiMessageResponse(
        id=message.id,
        role=message.role,
        text=message.text,
        modality=message.modality,
        seq=message.seq,
        created_at=message.created_at,
        has_audio=bool(message.audio_mtime) or encoded is not None,
        audio_base64=encoded,
        audio_mime=audio_mime if encoded else None,
    )


def _detail_response(
    session: Session,
    conversation: AiConversation,
    *,
    audio_by_message_id: dict[int, bytes] | None = None,
    audio_mime: str | None = None,
) -> AiConversationDetailResponse:
    messages = ordered_messages(session, conversation.id)
    audio_map = audio_by_message_id or {}
    return AiConversationDetailResponse(
        id=conversation.id,
        language_code=conversation.language_code,
        cefr_level=conversation.cefr_level,
        title=conversation.title,
        created_at=conversation.created_at,
        updated_at=conversation.updated_at,
        messages=[
            _message_response(
                m,
                audio_bytes=audio_map.get(m.id),
                audio_mime=audio_mime if m.id in audio_map else None,
            )
            for m in messages
        ],
    )


def _wants_ndjson(request: Request) -> bool:
    accept = (request.headers.get("accept") or "").lower()
    return "application/x-ndjson" in accept or request.query_params.get("stream") == "1"


@router.post("", response_model=AiConversationDetailResponse, status_code=status.HTTP_201_CREATED)
def start_conversation(
    body: ConversationCreateRequest,
    background_tasks: BackgroundTasks,
    current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    try:
        conversation, opener_audio = create_conversation(
            session,
            current_user,
            language_code=body.language_code,
            modality=body.modality,
            cefr_level=body.cefr_level,
            opener=body.opener,
            topic=body.topic,
            context=body.context,
        )
    except ValueError as exc:
        raise ValidationError(str(exc)) from exc
    audio_by_id: dict[int, bytes] = {}
    if opener_audio:
        messages = ordered_messages(session, conversation.id)
        if messages and messages[0].id is not None:
            audio_by_id[messages[0].id] = opener_audio
            background_tasks.add_task(
                persist_and_stamp_message_audio,
                messages[0].id,
                opener_audio,
                AUDIO_MIME_MP3,
            )
    return _detail_response(
        session,
        conversation,
        audio_by_message_id=audio_by_id,
        audio_mime=AUDIO_MIME_MP3 if audio_by_id else None,
    )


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
    current_user: User = Depends(get_current_admin_user),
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
    current_user: User = Depends(get_current_admin_user),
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


@router.post("/{conversation_id}/audio-turn")
async def post_audio_turn(
    conversation_id: int,
    request: Request,
    background_tasks: BackgroundTasks,
    audio: UploadFile = File(...),
    current_user: User = Depends(get_current_admin_user),
    session: Session = Depends(get_session),
):
    audio_bytes = await audio.read()
    if not audio_bytes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, detail="Audio is required"
        )
    mime_type = audio.content_type or ""
    filename = audio.filename
    if _wants_ndjson(request):
        def lines():
            try:
                for event in iter_audio_turn_events(
                    user=current_user,
                    conversation_id=conversation_id,
                    audio_bytes=audio_bytes,
                    mime_type=mime_type,
                    filename=filename,
                ):
                    yield json.dumps(event) + "\n"
            except ValidationError as exc:
                yield json.dumps({"type": "error", "message": str(exc)}) + "\n"

        return StreamingResponse(lines(), media_type="application/x-ndjson")

    conversation, user_msg, assistant_msg, reply_audio, audio_mime = add_audio_turn(
        session,
        current_user,
        conversation_id,
        audio_bytes=audio_bytes,
        mime_type=mime_type,
        filename=filename,
        persist_audio=lambda *args, **kwargs: None,
    )
    if reply_audio and assistant_msg.id is not None:
        background_tasks.add_task(
            persist_and_stamp_message_audio,
            assistant_msg.id,
            reply_audio,
            audio_mime,
        )
    audio_by_id = {assistant_msg.id: reply_audio} if reply_audio else {}
    return MessageTurnResponse(
        conversation=_detail_response(
            session,
            conversation,
            audio_by_message_id=audio_by_id,
            audio_mime=audio_mime,
        ),
        user_message=_message_response(user_msg),
        assistant_message=_message_response(
            assistant_msg, audio_bytes=reply_audio, audio_mime=audio_mime
        ),
    )


@router.post("/{conversation_id}/reply", response_model=AssistantMessageResponse)
def post_assistant_reply(
    conversation_id: int,
    body: ReplyRequest = ReplyRequest(),
    current_user: User = Depends(get_current_admin_user),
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
    audio_bytes, media_type = get_message_audio_bytes(
        session, current_user.id, conversation_id, message_id
    )
    return Response(content=audio_bytes, media_type=media_type)
