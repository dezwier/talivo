"""Tests for public feedback endpoint."""
from fastapi import status


def test_feedback_submit_returns_ok(client, monkeypatch):
    delivered = {"count": 0}

    def _fake_deliver(payload, meta):  # noqa: ANN001
        delivered["count"] += 1

    monkeypatch.setattr(
        "app.api.v1.endpoints.feedback.deliver_feedback_email",
        _fake_deliver,
    )

    response = client.post(
        "/api/v1/feedback",
        json={
            "name": "Test User",
            "email": "test@example.com",
            "subject": "Great app",
            "message": "Please add more grammar examples.",
            "source": "talivo.org",
        },
    )

    assert response.status_code == status.HTTP_200_OK
    assert response.json()["ok"] is True
    assert delivered["count"] == 1


def test_feedback_honeypot_skips_delivery(client, monkeypatch):
    delivered = {"count": 0}

    def _fake_deliver(payload, meta):  # noqa: ANN001
        delivered["count"] += 1

    monkeypatch.setattr(
        "app.api.v1.endpoints.feedback.deliver_feedback_email",
        _fake_deliver,
    )

    response = client.post(
        "/api/v1/feedback",
        json={
            "name": "Spam Bot",
            "email": "bot@example.com",
            "subject": "Ignore",
            "message": "Spam message",
            "honeypot": "filled",
        },
    )

    assert response.status_code == status.HTTP_200_OK
    assert response.json()["ok"] is True
    assert delivered["count"] == 0
