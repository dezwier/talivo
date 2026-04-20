"""Topics sharing endpoints."""

from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session, select

from app.api.v1.endpoints.topics_shared import (
    build_topic_response,
    is_accepted_share,
    user_is_first_owner,
)
from app.core.database import get_session
from app.core.security import get_current_user
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.language_script import LanguageScript
from app.models.models import Lemma, Topic, User
from app.models.user_lemma_script import UserLemmaScript
from app.models.user_notification import UserNotification, UserNotificationType
from app.models.user_topic import UserTopic
from app.schemas.topic import ShareTopicRequest, TopicResponse, TopicShareDecisionResponse
from app.services.lemma_script_service import build_default_script_text_subquery
from app.services.push_service import send_topic_sharing_notification

router = APIRouter(prefix="/topics", tags=["topics"])


@router.post("/{topic_id}/share", response_model=TopicResponse)
async def share_topic(
    topic_id: int,
    request: ShareTopicRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Create or refresh a pending share request for a private topic."""
    if not getattr(current_user, "is_admin", False):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only admins can share topics")
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    if not user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the topic owner can share a topic",
        )
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Only private topics can be shared")
    target_user = session.get(User, request.target_user_id)
    if not target_user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Target user not found")
    if request.target_user_id == current_user.id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot share topic with yourself")

    user_topic = session.exec(
        select(UserTopic).where(UserTopic.user_id == request.target_user_id, UserTopic.topic_id == topic_id)
    ).first()
    now = datetime.utcnow()
    if not user_topic:
        user_topic = UserTopic(
            user_id=request.target_user_id,
            topic_id=topic_id,
            liked=False,
            subscribed=False,
            shared=False,
            owner=request.is_co_owner,
            share_status=TopicShareStatus.PENDING.value,
            share_requested_by_user_id=current_user.id,
            share_requested_at=now,
            share_responded_at=None,
        )
        session.add(user_topic)
    else:
        if is_accepted_share(user_topic):
            role_changed = bool(user_topic.owner) != bool(request.is_co_owner)
            user_topic.owner = request.is_co_owner
            user_topic.shared = True
            user_topic.share_status = TopicShareStatus.ACCEPTED.value
            session.add(user_topic)
            session.commit()
            if role_changed:
                promoted_to_co_owner = bool(request.is_co_owner)
                role_type = (
                    UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_CO_OWNER
                    if promoted_to_co_owner
                    else UserNotificationType.TOPIC_SHARE_REQUEST_ROLE_VIEWER
                )
                send_topic_sharing_notification(
                    session,
                    recipient_user_id=request.target_user_id,
                    notification_type=role_type,
                    topic_id=topic_id,
                    actor_user_id=current_user.id,
                    title=(
                        f"{current_user.username} made you a co-owner of a topic island"
                        if promoted_to_co_owner
                        else f"{current_user.username} made you a viewer of a topic island"
                    ),
                    body=topic.name,
                    data_type=role_type,
                    actor_username=current_user.username,
                )
            session.refresh(topic)
            return build_topic_response(topic, session, current_user)

        user_topic.shared = False
        user_topic.owner = request.is_co_owner
        user_topic.share_status = TopicShareStatus.PENDING.value
        user_topic.share_requested_by_user_id = current_user.id
        user_topic.share_requested_at = now
        user_topic.share_responded_at = None
        session.add(user_topic)

    session.commit()
    send_topic_sharing_notification(
        session,
        recipient_user_id=request.target_user_id,
        notification_type=UserNotificationType.TOPIC_SHARE_REQUEST_RECEIVED,
        topic_id=topic_id,
        actor_user_id=current_user.id,
        title=f"{current_user.username} shared a topic island with you",
        body=topic.name,
        data_type=UserNotificationType.TOPIC_SHARE_REQUEST_RECEIVED,
        actor_username=current_user.username,
    )
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


@router.delete("/{topic_id}/share/{user_id}", response_model=TopicResponse)
async def unshare_topic(
    topic_id: int,
    user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Revoke accepted sharing for a user."""
    if not getattr(current_user, "is_admin", False):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only admins can manage topic sharing",
        )
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    if not user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only the topic owner can unshare")
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Only private topics can be unshared")
    user_topic = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id, UserTopic.user_id == user_id)
    ).first()
    if not user_topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic is not shared with this user")

    user_topic.shared = False
    user_topic.owner = False
    user_topic.share_status = TopicShareStatus.CANCELLED.value
    session.add(user_topic)
    session.commit()
    send_topic_sharing_notification(
        session,
        recipient_user_id=user_id,
        notification_type=UserNotificationType.TOPIC_SHARE_REQUEST_CANCELLED,
        topic_id=topic_id,
        actor_user_id=current_user.id,
        title=f"{current_user.username} removed your access to a topic island",
        body=topic.name,
        data_type=UserNotificationType.TOPIC_SHARE_REQUEST_CANCELLED,
        actor_username=current_user.username,
    )
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/share/{user_id}/cancel", response_model=TopicResponse)
async def cancel_share_topic_request(
    topic_id: int,
    user_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Cancel a pending share request (sender only)."""
    if not getattr(current_user, "is_admin", False):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only admins can manage topic sharing")
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    if not user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only the topic owner can cancel requests")
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Only private topics can be shared")
    user_topic = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id, UserTopic.user_id == user_id)
    ).first()
    if not user_topic or user_topic.share_status != TopicShareStatus.PENDING.value:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No pending request for this user")

    user_topic.shared = False
    user_topic.owner = False
    user_topic.share_status = TopicShareStatus.CANCELLED.value
    user_topic.share_responded_at = datetime.utcnow()
    session.add(user_topic)
    session.commit()

    request_notifications = session.exec(
        select(UserNotification).where(
            UserNotification.user_id == user_id,
            UserNotification.type == UserNotificationType.TOPIC_SHARE_REQUEST_RECEIVED,
            UserNotification.topic_id == topic_id,
            UserNotification.actor_user_id == current_user.id,
        )
    ).all()
    for notification in request_notifications:
        session.delete(notification)
    if request_notifications:
        session.commit()

    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/share/accept", response_model=TopicShareDecisionResponse)
async def accept_topic_share(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Accept an incoming topic share request."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    user_topic = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id, UserTopic.user_id == current_user.id)
    ).first()
    if not user_topic or user_topic.share_status != TopicShareStatus.PENDING.value:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No pending share request found")

    requester_id = user_topic.share_requested_by_user_id
    granted_owner = bool(user_topic.owner)
    user_topic.shared = True
    user_topic.share_status = TopicShareStatus.ACCEPTED.value
    user_topic.share_responded_at = datetime.utcnow()
    session.add(user_topic)
    session.commit()

    default_text_subquery = build_default_script_text_subquery()
    lemma_rows = session.exec(
        select(Lemma.id, Lemma.language_code)
        .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
        .join(ConceptTopic, Lemma.concept_id == ConceptTopic.concept_id)
        .where(ConceptTopic.topic_id == topic_id)
        .distinct()
    ).all()
    if lemma_rows:
        lemma_ids = [int(row.id) for row in lemma_rows if row.id is not None]
        default_script_rows = session.exec(
            select(LanguageScript.language_code, LanguageScript.script_id).where(
                LanguageScript.language_code.in_(list({str(row.language_code).lower() for row in lemma_rows})),
                LanguageScript.is_default == True,  # noqa: E712
            )
        ).all()
        default_script_by_lang = {str(row.language_code).lower(): int(row.script_id) for row in default_script_rows}
        units = [
            (int(row.id), default_script_by_lang.get(str(row.language_code).lower()))
            for row in lemma_rows
            if row.id is not None
        ]
        units = [(lemma_id, script_id) for lemma_id, script_id in units if script_id is not None]
        existing = session.exec(
            select(UserLemmaScript.lemma_id, UserLemmaScript.script_id).where(
                UserLemmaScript.user_id == current_user.id,
                UserLemmaScript.lemma_id.in_(lemma_ids),
            )
        ).all()
        existing_pairs = {(int(row.lemma_id), int(row.script_id)) for row in existing}
        for lemma_id, script_id in units:
            if (lemma_id, script_id) not in existing_pairs:
                session.add(
                    UserLemmaScript(
                        user_id=current_user.id,
                        lemma_id=lemma_id,
                        script_id=script_id,
                        leitner_bin=0,
                        next_review_at=None,
                    )
                )
        session.commit()

    if requester_id is not None:
        send_topic_sharing_notification(
            session,
            recipient_user_id=requester_id,
            notification_type=UserNotificationType.TOPIC_SHARE_REQUEST_ACCEPTED,
            topic_id=topic_id,
            actor_user_id=current_user.id,
            title=f"Accepted · {current_user.username}",
            body=f"{current_user.username} accepted your sharing request for topic island “{topic.name}”.",
            data_type=UserNotificationType.TOPIC_SHARE_REQUEST_ACCEPTED,
            actor_username=current_user.username,
        )
    session.refresh(topic)
    return TopicShareDecisionResponse(
        topic=build_topic_response(topic, session, current_user),
        is_co_owner=granted_owner,
    )


@router.post("/{topic_id}/share/decline", response_model=TopicResponse)
async def decline_topic_share(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Decline an incoming topic share request."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    user_topic = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id, UserTopic.user_id == current_user.id)
    ).first()
    if not user_topic or user_topic.share_status != TopicShareStatus.PENDING.value:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No pending share request found")

    requester_id = user_topic.share_requested_by_user_id
    user_topic.shared = False
    user_topic.owner = False
    user_topic.share_status = TopicShareStatus.DECLINED.value
    user_topic.share_responded_at = datetime.utcnow()
    session.add(user_topic)
    session.commit()
    if requester_id is not None:
        send_topic_sharing_notification(
            session,
            recipient_user_id=requester_id,
            notification_type=UserNotificationType.TOPIC_SHARE_REQUEST_DECLINED,
            topic_id=topic_id,
            actor_user_id=current_user.id,
            title=f"Declined · {current_user.username}",
            body=f"{current_user.username} declined your sharing request for topic island “{topic.name}”.",
            data_type=UserNotificationType.TOPIC_SHARE_REQUEST_DECLINED,
            actor_username=current_user.username,
        )
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)


@router.post("/{topic_id}/leave-shared", response_model=TopicResponse)
async def leave_shared_topic(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Recipient stops having a private topic shared with them."""
    topic = session.get(Topic, topic_id)
    if not topic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Topic not found")
    if topic.visibility != TopicVisibility.PRIVATE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only privately shared topics can be left this way",
        )
    if user_is_first_owner(session, topic_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Topic owners should manage sharing from topic settings",
        )

    user_topic = session.exec(
        select(UserTopic).where(UserTopic.topic_id == topic_id, UserTopic.user_id == current_user.id)
    ).first()
    if not user_topic or not is_accepted_share(user_topic):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="This topic is not shared with you")

    user_topic.shared = False
    user_topic.owner = False
    user_topic.share_status = TopicShareStatus.CANCELLED.value
    session.add(user_topic)
    session.commit()
    session.refresh(topic)
    return build_topic_response(topic, session, current_user)
