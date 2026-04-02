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
import time
from typing import Any

logger = logging.getLogger(__name__)

# #region agent log
_AGENT_DEBUG_LOG = "/Users/desiredewaele/git/archipelago/.cursor/debug-da8bbe.log"


def _agent_debug_ndjson(location: str, message: str, data: dict, hypothesis_id: str) -> None:
    try:
        payload = {
            "sessionId": "da8bbe",
            "timestamp": int(time.time() * 1000),
            "location": location,
            "message": message,
            "data": data,
            "hypothesisId": hypothesis_id,
        }
        with open(_AGENT_DEBUG_LOG, "a", encoding="utf-8") as f:
            f.write(json.dumps(payload) + "\n")
    except Exception:
        pass


# #endregion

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
        "sign_in_provider": sign_in_provider_normalized,
    }


def get_apple_sub_from_firebase_user(uid: str) -> tuple[str | None, str | None]:
    """
    Get Apple provider user id (sub) and email from a Firebase user's provider_data.
    Returns (sub, email) or (None, None) if Apple is not linked or on error.
    """
    from firebase_admin import auth
    _get_firebase_app()
    try:
        user_record = auth.get_user(uid)
    except Exception as e:
        logger.warning("Firebase get_user failed: %s", e)
        return None, None
    for info in getattr(user_record, "provider_data", []) or []:
        if getattr(info, "provider_id", None) == "apple.com":
            sub = getattr(info, "uid", None) or getattr(info, "raw_id", None)
            email = (getattr(info, "email", None) or "").strip().lower() or None
            return sub, email
    return None, None


def get_google_sub_from_firebase_user(uid: str) -> tuple[str | None, str | None]:
    """
    Get Google provider sub (and email) from a Firebase user's provider_data.
    Returns (sub, email) or (None, None) if Google is not linked or on error.
    """
    from firebase_admin import auth
    _get_firebase_app()
    try:
        user_record = auth.get_user(uid)
    except Exception as e:
        logger.warning("Firebase get_user failed: %s", e)
        return None, None
    for info in getattr(user_record, "provider_data", []) or []:
        if getattr(info, "provider_id", None) == "google.com":
            # Python SDK may use uid or raw_id for the provider's user id (Google sub).
            sub = getattr(info, "uid", None) or getattr(info, "raw_id", None)
            email = (getattr(info, "email", None) or "").strip().lower() or None
            return sub, email
    return None, None


def get_firebase_user_providers(uid: str) -> list[str]:
    """
    Return list of linked provider names for a Firebase user (e.g. ['password', 'google']).
    Used by GET /auth/linked-accounts when user has firebase_uid. Returns [] on error.
    """
    from firebase_admin import auth
    _get_firebase_app()
    try:
        user_record = auth.get_user(uid)
    except Exception as e:
        logger.warning("Firebase get_user failed: %s", e)
        return []
    provider_map = {"google.com": "google", "apple.com": "apple", "password": "password"}
    providers: list[str] = []
    for info in getattr(user_record, "provider_data", []) or []:
        pid = getattr(info, "provider_id", None)
        if pid and pid in provider_map and provider_map[pid] not in providers:
            providers.append(provider_map[pid])
    # Firebase user with email/password has provider_id "password" in provider_data
    if not providers and user_record.email and getattr(user_record, "password_hash", None):
        if "password" not in providers:
            providers.append("password")
    return providers


def ensure_firebase_uid_for_email_password(email: str, password: str) -> str:
    """
    Create or get a Firebase user with the given email and password (for lazy migration).
    Returns the Firebase UID. Raises ValueError if Firebase is not configured or operation fails.
    """
    from firebase_admin import auth
    _get_firebase_app()
    email_clean = (email or "").strip().lower()
    if not email_clean:
        raise ValueError("Email required for Firebase migration")
    try:
        user_record = auth.create_user(
            email=email_clean,
            password=password,
            email_verified=True,
        )
        return user_record.uid
    except auth.EmailAlreadyExistsError:
        user_record = auth.get_user_by_email(email_clean)
        try:
            auth.update_user(user_record.uid, password=password)
        except Exception:
            pass  # Keep existing password if update fails
        return user_record.uid
    except Exception as e:
        logger.warning("Firebase ensure user failed: %s", e)
        raise ValueError(f"Could not create Firebase user: {e}") from e


def delete_firebase_user(uid: str) -> None:
    """
    Delete the Firebase Auth user for this UID (best-effort).
    Logs failures but does not raise: app DB deletion has already committed.
    """
    # #region agent log
    _agent_debug_ndjson(
        "firebase_auth.py:delete_firebase_user",
        "entry",
        {"uid_len": len(uid or ""), "empty": not (uid and str(uid).strip())},
        "H1",
    )
    # #endregion
    if not uid or not str(uid).strip():
        return
    uid = str(uid).strip()
    try:
        from firebase_admin import auth
        _get_firebase_app()
        # #region agent log
        _agent_debug_ndjson(
            "firebase_auth.py:delete_firebase_user",
            "before auth.delete_user",
            {"uid_len": len(uid)},
            "H3",
        )
        # #endregion
        auth.delete_user(uid)
        logger.info("Deleted Firebase Auth user uid=%s", uid)
        # #region agent log
        _agent_debug_ndjson(
            "firebase_auth.py:delete_firebase_user",
            "delete_user ok",
            {"result": "deleted"},
            "H4",
        )
        # #endregion
    except Exception as e:
        # UserNotFoundError: already deleted — treat as success
        if type(e).__name__ == "UserNotFoundError":
            logger.info("Firebase Auth user already absent uid=%s", uid)
            # #region agent log
            _agent_debug_ndjson(
                "firebase_auth.py:delete_firebase_user",
                "user not found",
                {"result": "user_not_found"},
                "H4",
            )
            # #endregion
            return
        logger.warning("Firebase delete_user failed for uid=%s: %s", uid, e)
        # #region agent log
        _agent_debug_ndjson(
            "firebase_auth.py:delete_firebase_user",
            "delete_user error",
            {"exc_type": type(e).__name__},
            "H2",
        )
        # #endregion
