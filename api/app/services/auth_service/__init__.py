"""Auth helpers shared by the auth endpoints.

Previously ``api/v1/endpoints/auth_shared.py``, which four sibling endpoint
modules imported from. Endpoint modules must not import business helpers from
each other, so this lives in the service layer.
"""

from app.services.auth_service.accounts import (
    ensure_valid_language_codes,
    generate_unique_username,
)
from app.services.auth_service.providers import (
    ensure_firebase_provider_synced,
    get_providers,
    linked_providers_response,
    reconcile_unlinked_providers,
)
from app.services.auth_service.responses import (
    auth_response_for_user,
    create_auth_response_with_new_token,
    user_to_response,
)

__all__ = [
    "auth_response_for_user",
    "create_auth_response_with_new_token",
    "ensure_firebase_provider_synced",
    "ensure_valid_language_codes",
    "generate_unique_username",
    "get_providers",
    "linked_providers_response",
    "reconcile_unlinked_providers",
    "user_to_response",
]
