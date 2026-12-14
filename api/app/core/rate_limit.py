"""Talivo's request limits, on the shared lfd-api RateLimit (learnfromdata shared/api/SPEC.md).

Counted per rule and per caller: the user from the API's JWT, else the IP. Daily AI and export
allowances are not here: they are counted in the database (concept_service/quotas.py).
"""
from __future__ import annotations

from typing import Any

from lfd_api import Rule, bearer_user
from starlette.requests import Request

RULES = [
    Rule("/api/v1/lemma/generate", 300),  # lemma generation
    Rule("/api/v1/concept-image/generate", 200),
    Rule("/api/v1/concept-image/generate-caption", 60),  # caption from image
    Rule("/api/v1/concept-image/generate-captions", 30),  # batch captions
    Rule("/api/v1/concept-image/upload", 200),
    Rule("/api/v1/concept-image/daily-quota", None),  # a read, no AI
    Rule("/api/v1/lemma-audio/generate", 120),  # text-to-speech; also /generate-for-concept (one per card created)
    Rule("/api/v1/grammar-breakdown", 60),  # daily quota enforced by the endpoint
    Rule("/api/v1/grammar-breakdown/daily-quota", None),
    Rule("/api/v1/flashcard-export/pdf", 30),  # queues a worker export and waits for it
    Rule("/api/v1/dictionary", 300),  # read-only, paginated: users scroll through many pages
    Rule("/api/v1/feedback", 12),
    Rule("/api/v1/shop/checkout", 10, 3600),  # each one holds stock for 31 minutes
    Rule("/api/v1/shop/waitlist", 12),
    Rule("/api/v1/analytics/events", 60),  # batches of events from the phone
]


def _exempt(request: Request) -> bool:
    """Grammar-breakdown reads that never call the AI."""
    path = request.url.path
    if not path.startswith("/api/v1/grammar-breakdown/"):
        return False
    return path.endswith("/exists") or request.query_params.get("only_from_db", "").strip().lower() == "true"


def rate_limit_options() -> dict[str, Any]:
    from app.core.security import verify_token

    return {"rules": RULES, "default": Rule("", 300, 60), "key": bearer_user(verify_token), "exempt": _exempt}
