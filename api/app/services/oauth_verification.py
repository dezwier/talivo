"""
Verify OAuth ID tokens from Google and Apple.
Returns payload with sub (and email where provided) or raises on invalid token.
"""
import logging
from typing import Any

from app.core.config import settings

logger = logging.getLogger(__name__)

# Google
def verify_google_id_token(token: str) -> dict[str, Any]:
    """Verify Google OAuth2 ID token. Returns payload with sub, email, etc. Raises on invalid token.
    Accepts tokens from any of the configured client IDs (Web + iOS + Android)."""
    ids_str = settings.google_oauth_client_ids or ""
    allowed_audiences = [s.strip() for s in ids_str.split(",") if s.strip()]
    if not allowed_audiences:
        raise ValueError("Google OAuth is not configured (GOOGLE_OAUTH_CLIENT_IDS or GOOGLE_OAUTH_CLIENT_ID)")
    try:
        from google.oauth2 import id_token as id_token_module
        from google.auth.transport import requests as google_requests
        request = google_requests.Request()
        payload = id_token_module.verify_oauth2_token(
            token, request, allowed_audiences
        )
        return dict(payload)
    except Exception as e:
        # Log full detail so API logs show the real reason (audience mismatch, expired, etc.)
        logger.warning(
            "Google ID token verification failed: %s (allowed_audiences=%s)",
            e,
            [a[:20] + "..." if len(a) > 20 else a for a in allowed_audiences],
        )
        err_str = str(e).lower()
        if "audience" in err_str or "wrong audience" in err_str:
            raise ValueError(
                "Invalid Google ID token: wrong audience. Add the app's OAuth client ID to "
                "GOOGLE_OAUTH_CLIENT_IDS (comma-separated: Web, Android, iOS as used by the app)."
            ) from e
        raise ValueError(f"Invalid Google ID token: {e!s}") from e


# Apple
APPLE_KEYS_URL = "https://appleid.apple.com/auth/keys"
APPLE_ISSUER = "https://appleid.apple.com"

_apple_jwks_client: Any = None


def _apple_jwks_client_singleton() -> Any:
    """PyJWKClient caches JWKS; resolves the correct key for the token's kid (recommended vs manual JWK parse)."""
    global _apple_jwks_client
    if _apple_jwks_client is None:
        from jwt import PyJWKClient

        _apple_jwks_client = PyJWKClient(APPLE_KEYS_URL)
    return _apple_jwks_client


def _apple_allowed_audiences() -> list[str]:
    """Native iOS tokens use `aud` = bundle ID; web / OAuth uses Apple Services ID — allow both (comma-separated)."""
    raw = (settings.apple_client_id or "").strip()
    return [s.strip() for s in raw.split(",") if s.strip()]


def verify_apple_id_token(id_token: str) -> dict[str, Any]:
    """Verify Sign in with Apple identity token. Returns payload with sub, email (if shared). Raises on invalid token."""
    import jwt

    allowed_audiences = _apple_allowed_audiences()
    if not allowed_audiences:
        raise ValueError("Apple Sign In is not configured (APPLE_CLIENT_ID)")

    unverified: dict[str, Any] | None = None
    try:
        unverified = jwt.decode(id_token, options={"verify_signature": False})
        logger.info(
            "Apple id_token (unverified) aud=%s iss=%s",
            unverified.get("aud"),
            unverified.get("iss"),
        )
    except jwt.PyJWTError as e:
        logger.warning("Apple id_token parse failed: %s", e)

    try:
        signing_key = _apple_jwks_client_singleton().get_signing_key_from_jwt(id_token)
    except Exception as e:
        raise ValueError(f"Invalid Apple ID token: could not load Apple signing key ({e!s})") from e

    key = signing_key.key
    last_audience_error: jwt.PyJWTError | None = None
    for aud in allowed_audiences:
        try:
            payload = jwt.decode(
                id_token,
                key,
                algorithms=["RS256"],
                audience=aud,
                issuer=APPLE_ISSUER,
                leeway=60,
            )
            return dict(payload)
        except jwt.ExpiredSignatureError as e:
            raise ValueError(
                "Invalid Apple ID token: expired. Try linking again (complete Sign in with Apple promptly)."
            ) from e
        except jwt.InvalidAudienceError as e:
            last_audience_error = e
            continue
        except jwt.InvalidIssuerError as e:
            raise ValueError(f"Invalid Apple ID token: issuer mismatch ({e!s})") from e
        except jwt.PyJWTError as e:
            logger.warning(
                "Apple ID token verification failed: %s (allowed_audiences=%s)",
                e,
                allowed_audiences,
            )
            raise ValueError(f"Invalid Apple ID token: {e!s}") from e

    if last_audience_error is not None:
        logger.warning(
            "Apple ID token audience mismatch (tried %s, token aud=%s): %s",
            allowed_audiences,
            (unverified or {}).get("aud"),
            last_audience_error,
        )
        raise ValueError(
            "Invalid Apple ID token: audience mismatch. Native iOS tokens use your app bundle ID as `aud`; "
            "set APPLE_CLIENT_ID to a comma-separated list including that bundle ID and your Apple Services ID "
            "(e.g. com.example.app,your.services.id)."
        ) from last_audience_error
    raise ValueError("Invalid Apple ID token: no audience configured")
