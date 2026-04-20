#!/usr/bin/env python3
"""CI guardrail for auth/topics route contract parity."""

from __future__ import annotations

import os
import sys
from pathlib import Path

API_ROOT = Path(__file__).resolve().parents[1]
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

# Ensure import-time config checks have sensible defaults in CI/local runs.
os.environ.setdefault("DATABASE_URL", "sqlite:///./route_contracts.db")
os.environ.setdefault("SECRET_KEY", "route-contracts-secret")
os.environ.setdefault("ENVIRONMENT", "development")
os.environ.setdefault("API_CLIENT_SECRET", "")
import app.core.config as _config  # noqa: E402

_config.settings.assets_path = "/tmp/talivo_route_contract_assets"

from app.main import app  # noqa: E402


EXPECTED_ROUTE_METHODS = {
    ("/api/v1/auth/firebase", "post"),
    ("/api/v1/auth/login", "post"),
    ("/api/v1/auth/register", "post"),
    ("/api/v1/auth/google", "post"),
    ("/api/v1/auth/apple", "post"),
    ("/api/v1/auth/linked-accounts", "get"),
    ("/api/v1/auth/link/google", "post"),
    ("/api/v1/auth/link/apple", "post"),
    ("/api/v1/auth/link/{provider}", "delete"),
    ("/api/v1/auth/update-languages", "patch"),
    ("/api/v1/auth/update-leitner-config", "patch"),
    ("/api/v1/auth/upload-profile-image", "post"),
    ("/api/v1/auth/update-daily-goal", "patch"),
    ("/api/v1/auth/check-username", "get"),
    ("/api/v1/auth/update-profile", "patch"),
    ("/api/v1/auth/push-preferences", "get"),
    ("/api/v1/auth/push-preferences", "patch"),
    ("/api/v1/auth/subscription", "post"),
    ("/api/v1/auth/device-token", "post"),
    ("/api/v1/auth/delete-user-data", "delete"),
    ("/api/v1/auth/all-data", "delete"),
    ("/api/v1/auth/account", "delete"),
    ("/api/v1/topics", "get"),
    ("/api/v1/topics/shared-with-me", "get"),
    ("/api/v1/topics/your-islands", "get"),
    ("/api/v1/topics/shared-by-me", "get"),
    ("/api/v1/topics/quota", "get"),
    ("/api/v1/topics", "post"),
    ("/api/v1/topics/{topic_id}", "get"),
    ("/api/v1/topics/{topic_id}", "put"),
    ("/api/v1/topics/{topic_id}/like", "post"),
    ("/api/v1/topics/{topic_id}/subscribe", "post"),
    ("/api/v1/topics/{topic_id}/share", "post"),
    ("/api/v1/topics/{topic_id}/shared-with", "get"),
    ("/api/v1/topics/{topic_id}/share/{user_id}", "delete"),
    ("/api/v1/topics/{topic_id}/share/{user_id}/cancel", "post"),
    ("/api/v1/topics/{topic_id}/share/accept", "post"),
    ("/api/v1/topics/{topic_id}/share/decline", "post"),
    ("/api/v1/topics/{topic_id}/leave-shared", "post"),
    ("/api/v1/topics/{topic_id}", "delete"),
}


def main() -> int:
    openapi = app.openapi()
    actual = set()
    for path, path_item in openapi.get("paths", {}).items():
        for method in path_item.keys():
            if method.lower() in {"get", "post", "put", "patch", "delete"}:
                actual.add((path, method.lower()))

    missing = sorted(EXPECTED_ROUTE_METHODS - actual)
    extra = sorted(
        route
        for route in actual
        if route[0].startswith("/api/v1/auth") or route[0].startswith("/api/v1/topics")
        if route not in EXPECTED_ROUTE_METHODS
    )

    if missing:
        print("Missing route contracts:")
        for route in missing:
            print(f"  - {route[1].upper()} {route[0]}")
    if extra:
        print("Unexpected auth/topics route contracts:")
        for route in extra:
            print(f"  - {route[1].upper()} {route[0]}")

    if missing or extra:
        return 1

    print("Route contract check passed.")
    print(f"Checked {len(EXPECTED_ROUTE_METHODS)} expected auth/topics route-method contracts.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
