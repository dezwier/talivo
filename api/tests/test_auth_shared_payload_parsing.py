import pytest
from fastapi import HTTPException

from app.api.v1.endpoints.auth_shared import parse_apple_id_payload, parse_google_id_payload


def test_parse_google_id_payload_normalizes_values():
    sub, email = parse_google_id_payload({"sub": " 123 ", "email": " User@Example.com "})
    assert sub == "123"
    assert email == "user@example.com"


def test_parse_google_id_payload_rejects_missing_sub():
    with pytest.raises(HTTPException) as error:
        parse_google_id_payload({"email": "user@example.com"})
    assert error.value.status_code == 401


def test_parse_apple_id_payload_uses_fallback_email():
    sub, email = parse_apple_id_payload({"sub": "abc"}, fallback_email=" Person@Example.com ")
    assert sub == "abc"
    assert email == "person@example.com"


def test_parse_apple_id_payload_rejects_missing_sub():
    with pytest.raises(HTTPException) as error:
        parse_apple_id_payload({"email": "user@example.com"})
    assert error.value.status_code == 401
