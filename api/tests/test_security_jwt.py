"""
Regression tests for JWT issuance/verification in app.core.security.

These guard the migration from `python-jose` to `PyJWT`: the wire format and
secret key are unchanged, so tokens issued before the migration must still
verify after it.
"""
from __future__ import annotations

import time

import jwt as pyjwt
import pytest

from app.core.config import settings
from app.core.security import create_access_token, verify_token


def test_create_and_verify_roundtrip():
    token = create_access_token({"sub": "42"})
    assert isinstance(token, str)
    payload = verify_token(token)
    assert payload is not None
    assert payload["sub"] == "42"
    assert "exp" in payload


def test_verify_rejects_token_signed_with_other_key():
    other_token = pyjwt.encode(
        {"sub": "1", "exp": int(time.time()) + 60},
        "not-the-server-secret",
        algorithm=settings.algorithm,
    )
    assert verify_token(other_token) is None


def test_verify_rejects_expired_token():
    expired = pyjwt.encode(
        {"sub": "7", "exp": int(time.time()) - 5},
        settings.secret_key,
        algorithm=settings.algorithm,
    )
    assert verify_token(expired) is None


def test_verify_returns_none_for_garbage():
    assert verify_token("not.a.token") is None


def test_token_compatible_with_jose_format_when_available():
    """If `python-jose` is still installed locally, a token it issues must
    decode cleanly with the new PyJWT-based verifier (same key/algorithm)."""
    jose = pytest.importorskip("jose.jwt")
    legacy = jose.encode(
        {"sub": "99", "exp": int(time.time()) + 60},
        settings.secret_key,
        algorithm=settings.algorithm,
    )
    payload = verify_token(legacy)
    assert payload is not None
    assert payload["sub"] == "99"
