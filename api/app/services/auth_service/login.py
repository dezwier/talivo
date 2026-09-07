"""Auth login domain helpers.

Endpoints should stay focused on transport concerns and delegate stateful
account/identity workflows to this module.
"""

from __future__ import annotations

import logging

from sqlmodel import Session, select

from app.models.models import User, UserAuthIdentity
from app.services.auth_service.firebase import ensure_firebase_uid_for_email_password
from app.services.topic_service.default_subscriptions import ensure_default_topic_subscriptions

logger = logging.getLogger(__name__)


def create_oauth_user_with_identity(
    session: Session,
    *,
    provider: str,
    provider_user_id: str,
    username: str,
    email: str,
    lang_native: str,
    lang_learning: str,
    full_name: str | None,
    image_url: str | None = None,
    firebase_uid: str | None = None,
) -> User:
    """Create an OAuth-backed user and matching auth identity."""
    new_user = User(
        username=username,
        email=email,
        password=None,
        firebase_uid=firebase_uid,
        lang_native=lang_native,
        lang_learning=lang_learning,
        full_name=full_name,
        image_url=image_url,
        leitner_interval_start=5,
        daily_goal=10,
    )
    session.add(new_user)
    session.commit()
    session.refresh(new_user)
    session.add(
        UserAuthIdentity(
            user_id=new_user.id,
            provider=provider,
            provider_user_id=provider_user_id,
            email=email or None,
        )
    )
    session.commit()
    ensure_default_topic_subscriptions(session, new_user.id)
    return new_user


def try_link_firebase_identity_for_password_login(
    session: Session,
    *,
    user: User,
    password: str,
) -> None:
    """Best-effort Firebase UID link for email/password users.

    Kept non-blocking intentionally: login should succeed even if Firebase sync
    fails in the background path.
    """
    if user.firebase_uid is not None:
        return
    if not user.email or "@" not in user.email or "placeholder" in user.email.lower():
        return

    try:
        firebase_uid = ensure_firebase_uid_for_email_password(user.email, password)
        user.firebase_uid = firebase_uid
        session.add(user)
        existing_firebase_identity = session.exec(
            select(UserAuthIdentity).where(
                UserAuthIdentity.user_id == user.id,
                UserAuthIdentity.provider == "firebase",
            )
        ).first()
        if not existing_firebase_identity:
            session.add(
                UserAuthIdentity(
                    user_id=user.id,
                    provider="firebase",
                    provider_user_id=firebase_uid,
                    email=user.email,
                )
            )
        session.commit()
    except Exception as exc:  # pylint: disable=broad-exception-caught
        session.rollback()
        logger.warning(
            "Non-blocking Firebase identity link failed for user_id=%s: %s",
            user.id,
            exc,
        )


def ensure_password_identity(session: Session, *, user: User) -> None:
    """Ensure password identity row exists for email/password auth."""
    existing_password_identity = session.exec(
        select(UserAuthIdentity).where(
            UserAuthIdentity.user_id == user.id,
            UserAuthIdentity.provider == "password",
        )
    ).first()
    if existing_password_identity:
        return
    session.add(
        UserAuthIdentity(
            user_id=user.id,
            provider="password",
            provider_user_id=str(user.id),
        )
    )
    session.commit()
