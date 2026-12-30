"""Check one model question of a theory card (mcq, match, order or close) and normalise it."""
from __future__ import annotations

import random
import re
from typing import Any

QUESTION_TYPES = frozenset({"mcq", "match", "order", "close"})
QUESTION_KINDS = frozenset({"theory", "practice"})
_CLOSE_BLANK = "___"
# A prompt that points at its own card ("in this pattern", "the rule above"): in a quiz the card is
# out of sight, so the question cannot be answered. Prompts are in the learner's language: the app's
# languages with a fixed phrase for it are covered; the card rules ask the same of every language.
_THING = {
    "en": r"\b(?:this|the above)\s+(?:pattern|rule|card|lesson|conjugation|declension|paradigm)\b"
          r"|\b(?:pattern|rule|card|table|forms?|examples?)\s+(?:above|on the front|on the card|from the card)\b"
          r"|\bon (?:this|the) card\b",
    "nl": r"\b(?:dit|deze|dat|die)\s+(?:patroon|regel|kaart|les|vervoeging|verbuiging)\b",
    "de": r"\bdies(?:e|er|es|em|en)\s+(?:muster|regel|karte|lektion|konjugation|deklination)\b",
    "fr": r"\b(?:ce|cette)\s+(?:modèle|schéma|règle|carte|leçon|conjugaison|déclinaison)\b",
    "es": r"\b(?:este|esta)\s+(?:patrón|regla|tarjeta|lección|conjugación|declinación)\b",
    "it": r"\b(?:questo|questa)\s+(?:schema|modello|regola|carta|scheda|lezione|coniugazione|declinazione)\b",
    "pt": r"\b(?:este|esta)\s+(?:padrão|regra|cartão|carta|lição|conjugação|declinação)\b",
}
_POINTS_AT_CARD = re.compile("|".join(_THING.values()), re.IGNORECASE)


def points_at_card(prompt: str) -> bool:
    """Whether the prompt leans on its card ("in this pattern") and so cannot stand alone in a quiz."""
    return _POINTS_AT_CARD.search(prompt) is not None


def parse_question(item: object, *, seen_ids: set[str]) -> dict[str, Any] | None:
    """The question as stored (id, type, kind, prompt, explain and its type's fields), or None when
    it is broken, points at its card or its id was seen already; a kept id is added to ``seen_ids``."""
    if not isinstance(item, dict):
        return None
    qid = str(item.get("id") or "").strip()
    qtype = str(item.get("type") or "").strip().lower()
    prompt = str(item.get("prompt") or "").strip()
    explain = str(item.get("explain") or "").strip()
    if not qid or qid in seen_ids:
        return None
    if qtype not in QUESTION_TYPES or not prompt or points_at_card(prompt):
        return None

    payload: dict[str, Any] | None
    if qtype == "mcq":
        payload = _parse_mcq(item)
    elif qtype == "match":
        payload = _parse_match(item)
    elif qtype == "close":
        payload = _parse_close(item)
    else:
        payload = _parse_order(item)
    if payload is None:
        return None

    seen_ids.add(qid)
    out: dict[str, Any] = {
        "id": qid,
        "type": qtype,
        "kind": _parse_kind(item, qtype=qtype),
        "prompt": prompt,
        "explain": explain,
    }
    out.update(payload)
    return out


def _parse_kind(item: dict[str, Any], *, qtype: str) -> str:
    if qtype == "close":
        return "practice"
    raw = str(item.get("kind") or "").strip().lower()
    if raw in QUESTION_KINDS:
        return raw
    if qtype == "order":
        return "practice"
    return "theory"


def _parse_mcq(item: dict[str, Any]) -> dict[str, Any] | None:
    choices_raw = item.get("choices")
    correct_id = str(item.get("correct_id") or "").strip()
    if not isinstance(choices_raw, list) or len(choices_raw) != 4 or not correct_id:
        return None
    choices: list[dict[str, str]] = []
    ids: set[str] = set()
    for choice in choices_raw:
        if not isinstance(choice, dict):
            return None
        cid = str(choice.get("id") or "").strip()
        text = str(choice.get("text") or "").strip()
        if not cid or not text or cid in ids:
            return None
        ids.add(cid)
        choices.append({"id": cid, "text": text})
    if correct_id not in ids:
        return None
    # Models often emit the correct choice first; shuffle so clients are not
    # biased even before the Flutter shuffle runs.
    random.shuffle(choices)
    return {"choices": choices, "correct_id": correct_id}


def _parse_match(item: dict[str, Any]) -> dict[str, Any] | None:
    pairs_raw = item.get("pairs")
    if not isinstance(pairs_raw, list) or not 3 <= len(pairs_raw) <= 4:
        return None
    pairs: list[dict[str, str]] = []
    lefts: set[str] = set()
    rights: set[str] = set()
    for pair in pairs_raw:
        if not isinstance(pair, dict):
            return None
        left = str(pair.get("left") or "").strip()
        right = str(pair.get("right") or "").strip()
        if not left or not right or left in lefts or right in rights:
            return None
        lefts.add(left)
        rights.add(right)
        pairs.append({"left": left, "right": right})
    return {"pairs": pairs}


def _parse_order(item: dict[str, Any]) -> dict[str, Any] | None:
    tokens_raw = item.get("tokens")
    correct_raw = item.get("correct")
    if not isinstance(tokens_raw, list) or not isinstance(correct_raw, list):
        return None
    if not 3 <= len(tokens_raw) <= 6 or len(tokens_raw) != len(correct_raw):
        return None
    tokens = [str(t).strip() for t in tokens_raw]
    correct = [str(t).strip() for t in correct_raw]
    if any(not t for t in tokens) or any(not t for t in correct):
        return None
    if sorted(tokens) != sorted(correct):
        return None
    return {"tokens": tokens, "correct": correct}


def _parse_close(item: dict[str, Any]) -> dict[str, Any] | None:
    sentence = str(item.get("sentence") or "").strip()
    correct_raw = item.get("correct")
    if isinstance(correct_raw, list):
        return None
    correct = str(correct_raw or "").strip()
    if not sentence or not correct:
        return None
    if sentence.count(_CLOSE_BLANK) != 1:
        return None
    return {"sentence": sentence, "correct": correct}
