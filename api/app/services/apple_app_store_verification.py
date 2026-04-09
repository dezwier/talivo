"""
Apple App Store server-side subscription verification via verifyReceipt.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any, Optional

import requests

from app.core.config import settings

_PRODUCTION_VERIFY_RECEIPT_URL = "https://buy.itunes.apple.com/verifyReceipt"
_SANDBOX_VERIFY_RECEIPT_URL = "https://sandbox.itunes.apple.com/verifyReceipt"


@dataclass
class AppStoreSubscriptionInfo:
    """Result of successful App Store subscription verification."""

    expires_at_utc: datetime
    status: str  # active | in_grace_period | canceled | expired
    product_id: Optional[str] = None
    original_transaction_id: Optional[str] = None


class AppStoreVerificationError(Exception):
    """Raised when App Store verification fails."""


def _to_utc_from_millis(raw: str | int | None) -> Optional[datetime]:
    if raw is None:
        return None
    try:
        value = int(raw)
        return datetime.fromtimestamp(value / 1000, tz=timezone.utc)
    except (TypeError, ValueError):
        return None


def _status_from_receipt_item(item: dict[str, Any], now_utc: datetime) -> str:
    """
    Map receipt fields to normalized status.
    """
    if item.get("cancellation_date_ms"):
        return "canceled"

    expiry = _to_utc_from_millis(item.get("expires_date_ms"))
    if not expiry:
        return "expired"

    if expiry <= now_utc:
        return "expired"

    # Billing retry period means temporary payment issue while Apple can still grant grace access.
    if str(item.get("is_in_billing_retry_period", "0")) == "1":
        return "in_grace_period"

    return "active"


def _post_verify_receipt(url: str, receipt_data: str, shared_secret: str) -> dict[str, Any]:
    body = {
        "receipt-data": receipt_data,
        "password": shared_secret,
        "exclude-old-transactions": True,
    }
    try:
        response = requests.post(url, json=body, timeout=20)
    except requests.RequestException as e:
        raise AppStoreVerificationError(f"Failed to contact App Store verification service: {e}") from e

    if response.status_code != 200:
        raise AppStoreVerificationError(
            f"App Store verification failed with HTTP {response.status_code}: {response.text[:300]}"
        )
    try:
        return response.json()
    except ValueError as e:
        raise AppStoreVerificationError("App Store verification returned invalid JSON.") from e


def verify_app_store_subscription(
    purchase_token: str,
    expected_product_id: Optional[str] = None,
) -> AppStoreSubscriptionInfo:
    """
    Verify an App Store subscription receipt and return normalized subscription info.

    Args:
        purchase_token: Base64 receipt data from iOS purchase verificationData.serverVerificationData.
        expected_product_id: Optional product id to prefer/filter (e.g. premium_monthly).
    """
    shared_secret = (settings.apple_shared_secret or "").strip()
    if not shared_secret:
        raise AppStoreVerificationError(
            "App Store verification is not configured. Set APPLE_SHARED_SECRET."
        )
    if not purchase_token.strip():
        raise AppStoreVerificationError("Missing App Store purchase token/receipt.")

    # Try production first, then sandbox if Apple indicates sandbox receipt (status=21007).
    data = _post_verify_receipt(_PRODUCTION_VERIFY_RECEIPT_URL, purchase_token, shared_secret)
    status_code = int(data.get("status", -1))
    if status_code == 21007:
        data = _post_verify_receipt(_SANDBOX_VERIFY_RECEIPT_URL, purchase_token, shared_secret)
        status_code = int(data.get("status", -1))

    if status_code != 0:
        raise AppStoreVerificationError(
            f"App Store receipt is invalid (status={status_code})."
        )

    receipt = data.get("receipt") or {}
    if settings.apple_bundle_id:
        bundle_id = (receipt.get("bundle_id") or "").strip()
        if bundle_id and bundle_id != settings.apple_bundle_id:
            raise AppStoreVerificationError(
                f"Receipt bundle id mismatch. Expected {settings.apple_bundle_id}, got {bundle_id}."
            )

    latest = data.get("latest_receipt_info") or []
    if not isinstance(latest, list) or not latest:
        # Fallback for some receipts where in_app exists but latest_receipt_info is absent.
        latest = receipt.get("in_app") or []
    if not isinstance(latest, list) or not latest:
        raise AppStoreVerificationError("No subscription transactions found in App Store receipt.")

    def _sort_key(item: dict[str, Any]) -> int:
        try:
            return int(item.get("expires_date_ms") or 0)
        except (TypeError, ValueError):
            return 0

    sorted_items = sorted(latest, key=_sort_key, reverse=True)

    # Prefer expected product id if present.
    chosen: Optional[dict[str, Any]] = None
    normalized_expected = (expected_product_id or "").strip()
    if normalized_expected:
        for item in sorted_items:
            if (item.get("product_id") or "").strip() == normalized_expected:
                chosen = item
                break
    if chosen is None:
        chosen = sorted_items[0]

    expires_at_utc = _to_utc_from_millis(chosen.get("expires_date_ms"))
    if not expires_at_utc:
        raise AppStoreVerificationError("Could not parse App Store subscription expiry.")

    now_utc = datetime.now(timezone.utc)
    status = _status_from_receipt_item(chosen, now_utc)

    return AppStoreSubscriptionInfo(
        expires_at_utc=expires_at_utc,
        status=status,
        product_id=(chosen.get("product_id") or None),
        original_transaction_id=(chosen.get("original_transaction_id") or chosen.get("transaction_id") or None),
    )
