"""
API v1 router aggregation.
"""
from fastapi import APIRouter
from lfd_account import account_router, username_router
from lfd_moderation.fastapi import admin_router, user_router
from lfd_notifications.inbox import router as inbox_router
from lfd_social.fastapi import router as social_router

from app.api.v1.endpoints import (
    admin,
    admin_cards,
    admin_course,
    course,
    admin_lfd,
    admin_shop,
    analytics_events,
    auth_login,
    auth_profile,
    auth_subscription,
    concept_image,
    concepts,
    config,
    dictionary,
    feedback,
    flashcard_export,
    flashcard_exports,
    grammar_breakdown,
    grammar_catalog,
    languages,
    lemma,
    lemma_audio,
    lemma_generation,
    lessons,
    shop,
    topics_read,
    topics_sharing,
    topics_social,
    topics_write,
    user_lemma_stats,
    users,
)
from app.core.database import get_session
from app.core.security import get_current_admin_user, get_current_user
from app.models.models import User
from app.schemas.common import AvailabilityResponse
from app.services.auth_service import profile
from app.services.moderation import LEGACY_FIELDS, reports
from app.services.notification_service.inbox import inbox
from app.services.notification_service.inbox import view as inbox_view
from app.services.notification_service.push import device_tokens
from app.services.social import public_users, relationships

api_router = APIRouter()

# Include all endpoint routers
# Note: Each router already defines its own prefix, so we don't add another one here
# DELETE /account/data and DELETE /account (shared lfd-account)
api_router.include_router(
    account_router(
        current_user=get_current_user,
        get_session=get_session,
        delete_data=lambda session, user: profile.delete_all_data_keep_account(session, user.id),
        delete_account=lambda session, user: profile.delete_account(session, user.id),
        data_description="Delete everything the user made or learned; keep the account and sign-in.",
    )
)
api_router.include_router(auth_login.router)
api_router.include_router(auth_profile.router)
# GET /auth/check-username (shared lfd-account)
api_router.include_router(
    username_router(
        model=User,
        current_user=get_current_user,
        get_session=get_session,
        response_model=AvailabilityResponse,
        description="Check if a username is available (excluding current user's username).",
        query_description="Username to check",
    )
)
# POST /auth/device-token (shared lfd-notifications)
api_router.include_router(
    device_tokens.router(current_user=get_current_user, get_session=get_session), prefix="/auth"
)
api_router.include_router(auth_subscription.router)
api_router.include_router(feedback.router)
api_router.include_router(shop.router)
api_router.include_router(analytics_events.router)
api_router.include_router(config.router)
api_router.include_router(languages.router)
api_router.include_router(dictionary.router)
api_router.include_router(concepts.router)
api_router.include_router(lemma.router)
api_router.include_router(topics_read.router)
api_router.include_router(topics_write.router)
api_router.include_router(topics_social.router)
api_router.include_router(topics_sharing.router)
api_router.include_router(lemma_generation.router)
api_router.include_router(concept_image.router)
api_router.include_router(lemma_audio.router)
api_router.include_router(grammar_breakdown.router)
api_router.include_router(grammar_catalog.router)
api_router.include_router(flashcard_export.router)
api_router.include_router(flashcard_exports.router)
api_router.include_router(lessons.router)
api_router.include_router(course.router)
api_router.include_router(user_lemma_stats.router)
api_router.include_router(users.router)
api_router.include_router(
    inbox_router(inbox, current_user=get_current_user, get_session=get_session, view=inbox_view)
)
api_router.include_router(admin.router)
api_router.include_router(admin_cards.router)
api_router.include_router(admin_course.router)
api_router.include_router(admin_shop.router)
# Users and Ops on the shared admin (lfd-admin)
api_router.include_router(admin_lfd.router, prefix="/admin/lfd")
# Reports and the admin queue (shared lfd-moderation)
api_router.include_router(
    admin_router(reports, admin_user=get_current_admin_user, get_session=get_session),
    prefix="/admin/content-reports",
)
api_router.include_router(
    user_router(
        reports,
        current_user=get_current_user,
        get_session=get_session,
        aliases=LEGACY_FIELDS,
        default_type="card",
    ),
    prefix="/content-reports",
)
api_router.include_router(
    social_router(relationships, current_user=get_current_user, get_session=get_session, user_out=public_users)
)

