"""Talivo premium: the shared lfd-premium (learnfromdata shared/premium) with Talivo's
products and store keys. What premium unlocks stays in the features that check it.
"""

from lfd_premium import StoreConfig, Subscriptions

from app.core.config import settings
from app.models.subscription import Subscription

PREMIUM_PRODUCT_IDS = frozenset({"talivo_premium_monthly", "talivo_premium_yearly"})

subscriptions = Subscriptions(Subscription)


def store_config() -> StoreConfig:
    return StoreConfig(
        product_ids=PREMIUM_PRODUCT_IDS,
        apple_bundle_id=settings.apple_bundle_id,
        apple_shared_secret=settings.apple_shared_secret,
        google_play_package_name=settings.google_play_package_name,
        google_play_credentials_json=settings.google_play_credentials_json,
    )


is_user_subscriber = subscriptions.is_active
get_subscriber_user_ids = subscriptions.active_user_ids
active_subscriber_subquery = subscriptions.active_subquery
grant_legacy_subscription = subscriptions.grant
revoke_user_subscriber_access = subscriptions.revoke
