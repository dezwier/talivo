"""Shared job-status contract for queue producers and workers."""
from __future__ import annotations

import json
from datetime import datetime
from typing import Any, Dict, Optional

JOB_STATUS_PREFIX = "job_status:"
CARD_SETUP_PREFIX = "card_setup:"
JOB_STATUS_TTL = 86400
CARD_SETUP_TTL = 86400


def job_status_key(job_id: str) -> str:
    return f"{JOB_STATUS_PREFIX}{job_id}"


def card_setup_key(concept_id: int) -> str:
    return f"{CARD_SETUP_PREFIX}{concept_id}"


def decode_job_status(raw: Any) -> Optional[Dict[str, Any]]:
    if raw is None:
        return None
    if isinstance(raw, bytes):
        raw = raw.decode("utf-8")
    return json.loads(raw)


def coalesce_created_at(previous_status: Optional[Dict[str, Any]], fallback: datetime) -> str:
    if previous_status and previous_status.get("created_at"):
        return str(previous_status["created_at"])
    return fallback.isoformat()


def make_pending_lemma_status(
    *,
    job_id: str,
    term: str,
    target_language: str,
    created_at: datetime,
) -> Dict[str, Any]:
    return {
        "job_id": job_id,
        "status": "pending",
        "term": term,
        "target_language": target_language,
        "created_at": created_at.isoformat(),
        "started_at": None,
        "completed_at": None,
        "result": None,
        "error": None,
    }


def make_pending_grammar_breakdown_status(
    *,
    job_id: str,
    concept_id: int,
    lemma_id: int,
    explanation_language_code: str,
    created_at: datetime,
) -> Dict[str, Any]:
    return {
        "job_id": job_id,
        "status": "pending",
        "job_type": "grammar_breakdown",
        "concept_id": concept_id,
        "lemma_id": lemma_id,
        "explanation_language_code": explanation_language_code,
        "created_at": created_at.isoformat(),
        "started_at": None,
        "completed_at": None,
        "result": None,
        "error": None,
    }


def make_pending_lemma_audio_status(
    *,
    job_id: str,
    lemma_id: int,
    created_at: datetime,
) -> Dict[str, Any]:
    return {
        "job_id": job_id,
        "status": "pending",
        "job_type": "lemma_audio",
        "lemma_id": lemma_id,
        "created_at": created_at.isoformat(),
        "started_at": None,
        "completed_at": None,
        "result": None,
        "error": None,
    }


def make_pending_image_status(
    *,
    job_id: str,
    concept_id: int,
    created_at: datetime,
) -> Dict[str, Any]:
    return {
        "job_id": job_id,
        "status": "pending",
        "job_type": "image",
        "concept_id": concept_id,
        "created_at": created_at.isoformat(),
        "started_at": None,
        "completed_at": None,
        "result": None,
        "error": None,
    }


def make_pending_grammar_practice_quiz_status(
    *,
    job_id: str,
    catalog_id: int,
    created_at: datetime,
) -> Dict[str, Any]:
    return {
        "job_id": job_id,
        "status": "pending",
        "job_type": "grammar_practice_quiz",
        "catalog_id": catalog_id,
        "created_at": created_at.isoformat(),
        "started_at": None,
        "completed_at": None,
        "result": None,
        "error": None,
    }
