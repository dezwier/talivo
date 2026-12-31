"""Fingerprint effective instructions, independent of model, source text and batch neighbours.

The scope travels with the digest so old versions can be checked against today's
builders without storing prompts or re-reading content. Only use bounded metadata here.
"""

import hashlib
import json
from functools import lru_cache


def _instructions(family, *scope):
    # Import builders lazily. They themselves load the YAML in this package.
    if family == "lemma":
        from app.services.lemma_service.word_details import rule_for
        from app.services.prompt_service import (
            build_lemma_static_user_prefix,
            lemma_batch_instructions,
        )

        code, pos, gender, articles, batch = scope
        prefix = build_lemma_static_user_prefix(
            target_language=code, entry_kind="word" if pos else "sentence", scripts=[],
            word_types={pos} if pos else set(), has_gender=gender, has_multiple_articles=articles,
        )
        # A schema change can invalidate the saved fields without changing the model-facing prose.
        rule = rule_for(code, pos)
        schema = [rule.fields, rule.number_forms, rule.single_words] if pos else []
        return [prefix, schema, lemma_batch_instructions(1) if batch else ""]
    if family == "breakdown":
        from app.services.lemma_service.word_details import prompt_rules
        from app.services.prompt_service import (
            build_grammar_breakdown_static_user_prefix,
        )

        code, reader, kind, variant, batch = scope
        prefix = build_grammar_breakdown_static_user_prefix(
            entry_kind=kind, phrase_language_code=code, explanation_language_code=reader,
            batch_size=1 if batch else None,
        )
        notes = sorted({
            v.note for rule in prompt_rules(code, None).values()
            for v in rule.variants if v.kind == variant and v.note
        }) if variant else []
        return [prefix, notes]
    if family == "catalog":
        from app.services.course_service.catalog_prompt import (
            LEVEL_COUNTS,
            build_course_catalog_prompt,
        )

        level, = scope
        return [
            build_course_catalog_prompt(
                native_name="N", learning_name="T", level=level, count=LEVEL_COUNTS[level],
                earlier_names=[] if level == "A1" else ["prior"], level_names=existing,
                symbol_decks=decks,
            )
            for existing in ([], ["first"])
            for decks in ([], ["deck"])
        ]
    if family == "card":
        from app.services.course_service import card_prompt as card

        # A pair whose readings the model writes names its learned language after the mode.
        mode, *rest = scope
        language = rest[0] if rest else None
        if mode == "batch":
            return [card.batch_prompt(language), card._ENTRY, card._sample()]
        return [card.card_prompt(language), card._sample(), card.repair_suffix([]) if mode == "retry" else ""]
    if family == "classify":
        from app.services.lemma_service.classification import classify_instructions

        return [classify_instructions()]
    raise ValueError(f"Unknown prompt family {family}")


@lru_cache(maxsize=65536)
def _version(family, *scope) -> str:
    data = json.dumps(_instructions(family, *scope), sort_keys=True, ensure_ascii=False).encode()
    digest = hashlib.sha256(data).hexdigest()[:24]
    return json.dumps([family, *scope, digest], separators=(",", ":"), ensure_ascii=False)


def lemma_version(code, context, gender, articles, *, batch=False) -> str:
    pos = (context.word_type or "").strip().lower()
    return _version("lemma", code.lower(), pos, bool(gender), bool(articles), batch)


def breakdown_version(code, reader, kind, note, *, batch=False) -> str:
    return _version("breakdown", code.lower(), reader.lower(), kind, note.rule.kind if note else "", batch)


def catalog_version(level: str) -> str:
    return _version("catalog", level)


def card_version(mode: str = "single", reading_language: str | None = None) -> str:
    """``reading_language``: the learned language of a pair whose readings the model writes
    (``course_service.readings.asked_language``); its cards have instructions of their own."""
    return _version("card", mode, reading_language) if reading_language else _version("card", mode)


def card_prompt_status(version: str | None, reading_language: str | None = None) -> str:
    """``prompt_status`` for a theory card of a pair: a card made without the readings its pair
    is asked for now (or with those of another pair) is outdated."""
    status = prompt_status(version)
    if status != "current":
        return status
    _family, _mode, *rest = json.loads(version)[:-1]
    return "current" if rest == ([reading_language] if reading_language else []) else "outdated"


def classify_version() -> str:
    return _version("classify")


def prompt_status(version: str | None) -> str:
    if not version:
        return "untracked"
    try:
        *scope, _digest = json.loads(version)
        return "current" if version == _version(*scope) else "outdated"
    except (ValueError, KeyError, TypeError, AttributeError):
        # A previous scope format or a removed level no longer matches.
        return "outdated"
