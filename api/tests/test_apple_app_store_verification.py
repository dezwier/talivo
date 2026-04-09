from datetime import datetime, timezone, timedelta

from app.services import apple_app_store_verification as service


class _FakeResponse:
    def __init__(self, status_code: int, payload: dict):
        self.status_code = status_code
        self._payload = payload
        self.text = str(payload)

    def json(self):
        return self._payload


def test_verify_app_store_subscription_falls_back_to_sandbox(monkeypatch):
    future_ms = int((datetime.now(timezone.utc) + timedelta(days=10)).timestamp() * 1000)

    calls = []

    def _fake_post(url, **_kwargs):  # noqa: ANN001
        calls.append(url)
        if "buy.itunes" in url:
            return _FakeResponse(200, {"status": 21007})
        return _FakeResponse(
            200,
            {
                "status": 0,
                "receipt": {"bundle_id": "ai.learnfromdata.talivo"},
                "latest_receipt_info": [
                    {
                        "product_id": "premium_monthly",
                        "expires_date_ms": str(future_ms),
                        "original_transaction_id": "orig-tx-1",
                        "is_in_billing_retry_period": "0",
                    }
                ],
            },
        )

    monkeypatch.setattr(service.settings, "apple_shared_secret", "secret")
    monkeypatch.setattr(service.settings, "apple_bundle_id", "ai.learnfromdata.talivo")
    monkeypatch.setattr(service.requests, "post", _fake_post)

    info = service.verify_app_store_subscription(
        purchase_token="receipt-base64",
        expected_product_id="premium_monthly",
    )

    assert len(calls) == 2
    assert info.status == "active"
    assert info.product_id == "premium_monthly"
    assert info.original_transaction_id == "orig-tx-1"


def test_verify_app_store_subscription_handles_expired(monkeypatch):
    past_ms = int((datetime.now(timezone.utc) - timedelta(days=1)).timestamp() * 1000)

    def _fake_post(_url, **_kwargs):  # noqa: ANN001
        return _FakeResponse(
            200,
            {
                "status": 0,
                "receipt": {"bundle_id": "ai.learnfromdata.talivo"},
                "latest_receipt_info": [
                    {
                        "product_id": "premium_monthly",
                        "expires_date_ms": str(past_ms),
                        "original_transaction_id": "orig-tx-exp",
                    }
                ],
            },
        )

    monkeypatch.setattr(service.settings, "apple_shared_secret", "secret")
    monkeypatch.setattr(service.settings, "apple_bundle_id", "ai.learnfromdata.talivo")
    monkeypatch.setattr(service.requests, "post", _fake_post)

    info = service.verify_app_store_subscription(purchase_token="receipt-base64")
    assert info.status == "expired"
