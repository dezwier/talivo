"""Google Play subscriptionsv2 status mapping — no live Play API calls."""
from datetime import datetime, timezone, timedelta

import pytest

from app.services.google_play_verification import (
    GooglePlayVerificationError,
    parse_google_play_subscription,
    play_status_from_subscription_state,
)


def _rfc3339(dt: datetime) -> str:
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%fZ")


def _payload(state: str, expiry: datetime, product_id: str = "talivo_premium_yearly") -> dict:
    return {
        "subscriptionState": state,
        "lineItems": [
            {
                "productId": product_id,
                "expiryTime": _rfc3339(expiry),
            }
        ],
    }


def test_canceled_auto_renew_with_future_expiry_is_active():
    """Play CANCELED means auto-renew off; the user is still paid through expiryTime."""
    future = datetime.now(timezone.utc) + timedelta(days=200)
    info = parse_google_play_subscription(
        _payload("SUBSCRIPTION_STATE_CANCELED", future)
    )
    assert info.status == "active"
    assert info.product_id == "talivo_premium_yearly"
    assert info.expires_at_utc > datetime.now(timezone.utc)


def test_canceled_with_past_expiry_is_expired():
    past = datetime.now(timezone.utc) - timedelta(days=1)
    info = parse_google_play_subscription(_payload("SUBSCRIPTION_STATE_CANCELED", past))
    assert info.status == "expired"


def test_on_hold_is_not_entitled_even_with_future_expiry():
    """Account hold is a payment failure; do not treat it like auto-renew cancel."""
    future = datetime.now(timezone.utc) + timedelta(days=10)
    info = parse_google_play_subscription(_payload("SUBSCRIPTION_STATE_ON_HOLD", future))
    assert info.status == "canceled"


def test_active_and_paused_and_grace_period():
    future = datetime.now(timezone.utc) + timedelta(days=30)
    assert parse_google_play_subscription(_payload("SUBSCRIPTION_STATE_ACTIVE", future)).status == "active"
    assert parse_google_play_subscription(_payload("SUBSCRIPTION_STATE_PAUSED", future)).status == "active"
    assert (
        parse_google_play_subscription(_payload("SUBSCRIPTION_STATE_IN_GRACE_PERIOD", future)).status
        == "in_grace_period"
    )
    assert parse_google_play_subscription(_payload("SUBSCRIPTION_STATE_EXPIRED", future)).status == "expired"


def test_missing_expiry_is_rejected():
    with pytest.raises(GooglePlayVerificationError, match="expiry"):
        parse_google_play_subscription({"subscriptionState": "SUBSCRIPTION_STATE_ACTIVE", "lineItems": []})


def test_play_status_helper_canceled_uses_expiry_cutoff():
    now = datetime(2026, 8, 19, 12, 0, tzinfo=timezone.utc)
    future = now + timedelta(hours=1)
    past = now - timedelta(hours=1)
    assert play_status_from_subscription_state("SUBSCRIPTION_STATE_CANCELED", future, now=now) == "active"
    assert play_status_from_subscription_state("SUBSCRIPTION_STATE_CANCELED", past, now=now) == "expired"
    assert play_status_from_subscription_state("SUBSCRIPTION_STATE_ON_HOLD", future, now=now) == "canceled"
