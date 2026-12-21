"""Which AI model's version of stored content a user sees.

Concept images and lemmas keep one version per model in the ``model`` column.
Breakdowns are keyed by source lemma version and record their writer separately.

The admin keeps two ordered lists, newest first (lfd_config ``ai_text_models`` and
``ai_image_models``). Which model's content people see is the admin's choice alone: everyone
sees the version of the first model on the list that has one, so older versions are the
fallback. (Admin tools may put one model first with ``model_order(kind, model)``.)

A model left out of the admin's list is hidden, except the one new content is made with
(``OPENAI_MODEL`` / ``OPENAI_IMAGE_MODEL``): it is always on the list, last when left off.
"""
from __future__ import annotations

from typing import Callable, Iterable, Literal, Optional, Sequence, TypeVar

from app.core.llm import get_llm
from app.services.generation_models import version_override

ModelKind = Literal["text", "image"]
T = TypeVar("T")

# What made everything stored before versions existed.
LEGACY_MODEL = "gpt-5-mini"
NEWEST = "newest"


def _dedupe(models: Iterable[object]) -> list[str]:
    out: list[str] = []
    for model in models:
        name = str(model or "").strip()
        if name and name not in out:
            out.append(name)
    return out


def default_text_models() -> list[str]:
    return _dedupe([get_llm().model, LEGACY_MODEL])


def default_image_models() -> list[str]:
    return _dedupe([get_llm().image_model, LEGACY_MODEL])


def current_model(kind: ModelKind) -> str:
    """The model new content of this kind is made with."""
    if override := version_override(kind):
        return override
    llm = get_llm()
    return llm.image_model if kind == "image" else llm.model


def admin_models(kind: ModelKind) -> list[str]:
    """The admin's list for this kind, newest first. The model new content is made with is
    always on it (last, when the admin left it off), so what it just made never disappears."""
    from app.services.platform_config.registry import PlatformConfigKey
    from app.services.platform_config.service import get_raw

    key = PlatformConfigKey.AI_IMAGE_MODELS if kind == "image" else PlatformConfigKey.AI_TEXT_MODELS
    value = get_raw(key)
    models = _dedupe(value if isinstance(value, list) else [])
    if not models:
        return default_image_models() if kind == "image" else default_text_models()
    return _dedupe([*models, current_model(kind)])


def normalize_preference(value: Optional[str]) -> Optional[str]:
    """None for "newest" (or blank), else the model name."""
    name = (value or "").strip()
    return None if not name or name.lower() == NEWEST else name


def model_order(kind: ModelKind, preference: Optional[str] = None) -> list[str]:
    """The models to look in, in order: the admin's list, ``preference`` first when given."""
    models = admin_models(kind)
    pinned = normalize_preference(preference)
    if pinned and pinned in models:
        return [pinned] + [m for m in models if m != pinned]
    return models


def pick_version(
    versions: Iterable[T],
    order: Sequence[str],
    model_of: Callable[[T], Optional[str]] = lambda v: getattr(v, "model", None),
) -> Optional[T]:
    """The version of the first model in ``order`` that has one; None when none does."""
    rank = {model: i for i, model in enumerate(order)}
    best: Optional[T] = None
    best_rank = len(rank)
    for version in versions:
        r = rank.get(model_of(version) or "", len(rank))
        if r < best_rank:
            best, best_rank = version, r
    return best


def validate_model_list(value: object) -> list[str]:
    """Admin value check: a non-empty list of model names."""
    if not isinstance(value, list) or not value:
        raise ValueError("a list of model names, newest first")
    if not all(isinstance(v, str) and v.strip() for v in value):
        raise ValueError("every model must be a non-empty name")
    return _dedupe(value)
