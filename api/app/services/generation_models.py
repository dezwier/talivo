"""Model selection for one scheduled or queued job, isolated from other requests.

Breakdowns have two identities. The lemma version determines which notes can be
displayed together. The writer is independent and can be cheaper.
"""
from __future__ import annotations

from contextlib import contextmanager
from contextvars import ContextVar
from typing import Iterator

from app.core.llm import get_llm

TEXT_MODELS = ("gpt-6-luna", "gpt-6.1-terra", "gpt-6.2-sol", "gpt-6.3-astra")
IMAGE_MODELS = ("gpt-image-2.5-flare", "gpt-image-2.5-sunburst")
MODEL_JOBS = ("vocab_image", "vocab_lemma", "vocab_breakdown", "theory_catalog", "theory_card")

_selection: ContextVar[tuple[str, str] | None] = ContextVar("generation_model", default=None)


def default_model(job: str) -> str:
    if job not in MODEL_JOBS:
        raise ValueError(f"job type {job!r} no longer exists")
    client = get_llm()
    return client.image_model if job == "vocab_image" else client.model


def choices(job: str) -> list[str]:
    models = IMAGE_MODELS if job == "vocab_image" else TEXT_MODELS
    return list(dict.fromkeys((*models, default_model(job))))


def resolve_model(job: str, model: str | None) -> str:
    if model is None or model == "":
        return default_model(job)
    if model not in choices(job):
        raise ValueError(f"Unsupported model for {job}: {model}")
    return model


@contextmanager
def using_model(job: str, model: str | None) -> Iterator[None]:
    token = _selection.set((job, resolve_model(job, model)))
    try:
        yield
    finally:
        _selection.reset(token)


def writer(feature: str) -> str | None:
    active = _selection.get()
    return active[1] if active and active[0] == feature else None


def version_override(kind: str) -> str | None:
    active = _selection.get()
    if not active or active[0] == "vocab_breakdown":
        return None
    return active[1] if (kind == "image") == (active[0] == "vocab_image") else None
