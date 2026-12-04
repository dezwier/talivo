"""
Verify Firebase ID tokens and return decoded claims (uid, email, etc.).
Uses Firebase Admin SDK; requires GOOGLE_APPLICATION_CREDENTIALS (path) or
FIREBASE_SERVICE_ACCOUNT_JSON (raw JSON string, e.g. for Railway).
We never overwrite GOOGLE_APPLICATION_CREDENTIALS so TTS and other Google APIs
keep using the existing env (or ADC).
"""
import json
import logging
import os
from typing import Any

logger = logging.getLogger(__name__)

_firebase_app = None


def _get_firebase_credentials():
    """
    Credentials for Firebase Admin SDK. Prefer FIREBASE_SERVICE_ACCOUNT_JSON
    (passed explicitly to init); otherwise Firebase uses GOOGLE_APPLICATION_CREDENTIALS.
    """
    json_str = os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
    if json_str:
        try:
            from firebase_admin import credentials
            info = json.loads(json_str)
            return credentials.Certificate(info)
        except Exception as e:
            logger.warning("Invalid FIREBASE_SERVICE_ACCOUNT_JSON: %s", e)
    return None


def _get_firebase_app():
    """Initialize Firebase Admin app once. Uses FIREBASE_SERVICE_ACCOUNT_JSON or GOOGLE_APPLICATION_CREDENTIALS."""
    global _firebase_app
    if _firebase_app is None:
        try:
            import firebase_admin
            if not firebase_admin._apps:
                cred = _get_firebase_credentials()
                _firebase_app = firebase_admin.initialize_app(cred) if cred else firebase_admin.initialize_app()
            else:
                _firebase_app = firebase_admin.get_app()
        except Exception as e:
            logger.exception("Firebase Admin init failed: %s", e)
            raise ValueError("Firebase is not configured") from e
    return _firebase_app


def verify_firebase_id_token(id_token: str) -> dict[str, Any]:
    """
    Verify a Firebase ID token and return decoded claims.
    Returns dict with at least: uid, email (if available), name, picture (if available).
    Raises ValueError on invalid or expired token.
    """
    from firebase_admin import auth
    _get_firebase_app()
    try:
        decoded = auth.verify_id_token(id_token)
    except auth.ExpiredIdTokenError as e:
        raise ValueError("Firebase token has expired") from e
    except auth.InvalidIdTokenError as e:
        # Log the real reason (e.g. wrong project/audience, malformed token)
        logger.warning("Firebase InvalidIdTokenError: %s", e)
        raise ValueError("Invalid Firebase token") from e
    except Exception as e:
        logger.warning("Firebase token verification failed: %s", e)
        raise ValueError("Invalid Firebase token") from e
    uid = decoded.get("uid")
    if not uid:
        raise ValueError("Firebase token missing uid")
    # Map Firebase sign_in_provider to our provider names (for linked-accounts UI)
    firebase_claims = decoded.get("firebase") or {}
    sign_in_provider = firebase_claims.get("sign_in_provider") or ""
    provider_map = {"google.com": "google", "apple.com": "apple", "password": "password"}
    sign_in_provider_normalized = provider_map.get(sign_in_provider)
    return {
        "uid": uid,
        "email": (decoded.get("email") or "").strip().lower() or None,
        "name": decoded.get("name"),
        "picture": decoded.get("picture"),
        "email_verified": bool(decoded.get("email_verified")),
        "sign_in_provider": sign_in_provider_normalized,
    }


def delete_firebase_user(uid: str) -> None:
    """
    Delete the Firebase Auth user for this UID (best-effort).
    Logs failures but does not raise: app DB deletion has already committed.
    """
    if not uid or not str(uid).strip():
        return
    uid = str(uid).strip()
    try:
        from firebase_admin import auth
        _get_firebase_app()
        auth.delete_user(uid)
        logger.info("Deleted Firebase Auth user uid=%s", uid)
    except Exception as e:
        # UserNotFoundError: already deleted — treat as success
        if type(e).__name__ == "UserNotFoundError":
            logger.info("Firebase Auth user already absent uid=%s", uid)
            return
        logger.warning("Firebase delete_user failed for uid=%s: %s", uid, e)
