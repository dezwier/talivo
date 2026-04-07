import json
import logging
import os

logger = logging.getLogger(__name__)


def configure_firebase_credentials_from_env() -> None:
    """
    Configure GOOGLE_APPLICATION_CREDENTIALS from FIREBASE_SERVICE_ACCOUNT_JSON.

    This is used by both FastAPI app startup and cron runner startup so push sends
    have credentials in all processes.
    """
    firebase_service_account_json = os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
    if not firebase_service_account_json:
        return
    try:
        parsed = json.loads(firebase_service_account_json)
        secrets_dir = "/app/secrets"
        os.makedirs(secrets_dir, exist_ok=True)
        credentials_path = os.path.join(secrets_dir, "firebase-admin.json")
        with open(credentials_path, "w", encoding="utf-8") as f:
            json.dump(parsed, f)
        os.environ["GOOGLE_APPLICATION_CREDENTIALS"] = credentials_path
        logger.info("Configured GOOGLE_APPLICATION_CREDENTIALS from FIREBASE_SERVICE_ACCOUNT_JSON")
    except Exception as e:
        logger.warning("Failed to parse/write FIREBASE_SERVICE_ACCOUNT_JSON: %s", e)

