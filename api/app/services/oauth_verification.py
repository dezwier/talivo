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


def _fetch_apple_public_key(token: str) -> Any:
    """Fetch Apple JWKS and return the public key for the token's kid."""
    import jwt
    import requests
    unverified = jwt.get_unverified_header(token)
    kid = unverified.get("kid")
    if not kid:
        raise ValueError("Apple token missing kid in header")
    resp = requests.get(APPLE_KEYS_URL, timeout=10)
    resp.raise_for_status()
    jwks = resp.json()
    for key in jwks.get("keys", []):
        if key.get("kid") == kid:
            return jwt.algorithms.RSAAlgorithm.from_jwk(key)
    raise ValueError("Apple public key not found for kid")


def verify_apple_id_token(id_token: str) -> dict[str, Any]:
    """Verify Sign in with Apple identity token. Returns payload with sub, email (if shared). Raises on invalid token."""
    if not settings.apple_client_id:
        raise ValueError("Apple Sign In is not configured (APPLE_CLIENT_ID)")
    try:
        import jwt
        public_key = _fetch_apple_public_key(id_token)
        payload = jwt.decode(
            id_token,
            public_key,
            audience=settings.apple_client_id,
            issuer=APPLE_ISSUER,
            algorithms=["RS256"],
        )
        return dict(payload)
    except jwt.PyJWTError as e:
        logger.warning("Apple ID token verification failed: %s", e)
        raise ValueError("Invalid Apple ID token") from e
    except Exception as e:
        logger.warning("Apple ID token verification failed: %s", e)
        raise ValueError("Invalid Apple ID token") from e
