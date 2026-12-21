"""Language × target POS rules for dictionary cards. No database or UI dependencies."""

from dataclasses import field

from pydantic.dataclasses import dataclass

from app.llm_config import load_config


@dataclass(frozen=True, config={"extra": "forbid"})
class Variant:
    kind: str
    instruction: str
    # When set, explain the saved pair on the back instead of showing it under the title.
    note: str = ""


@dataclass(frozen=True, config={"extra": "forbid"})
class WordRule:
    # Compact arrays in model output, named fields in storage/API, in display order.
    fields: tuple[str, ...] = ()
    forms: str = ""
    variants: tuple[Variant, ...] = ()
    convention: str = ""
    # A number marker in the final slot selects a different set of stored fields.
    number_forms: dict[str, tuple[str, ...]] = field(default_factory=dict)
    genders: tuple[str, ...] = ()
    single_words: bool = False
    choices: tuple[str, ...] = ()


def _load_rules():
    config = load_config("language_pos")
    by_name = {key: Variant(**v) for key, v in config["variants"].items()}

    def parse(variants=(), **values):
        return WordRule(variants=tuple(by_name[key] for key in variants), **values)

    rules = {
        code: {
            pos: parse(**values)
            for pos, values in entries.items()
        }
        for code, entries in config["languages"].items()
    }
    # Shared variants only fill gaps. An explicit POS rule always wins.
    for group in config["defaults"]:
        rule = parse(group["variants"])
        for code in group["languages"]:
            for pos in group["pos"]:
                rules.setdefault(code, {}).setdefault(pos, rule)
    return config["language_aliases"], config["pos_aliases"], rules


_BASE, _POS, _RULES = _load_rules()
_DEFAULT = WordRule()


def _language(code: str | None) -> str:
    code = (code or "").lower()
    return _BASE.get(code, code)


def _pos_key(pos: str) -> str:
    pos = pos.strip().lower()
    return _POS.get(pos, pos)


def rule_for(code: str | None, pos: str) -> WordRule:
    return _RULES.get(_language(code), {}).get(_pos_key(pos), _DEFAULT)


def variant_for(code: str, pos: str, kind: str | None) -> Variant | None:
    return next((v for v in rule_for(code, pos).variants if v.kind == kind), None)


def prompt_rules(code: str, word_types: set[str] | None) -> dict[str, WordRule]:
    """English POS hints select the chunk's rules. Validate against actual target POS later."""
    wanted = {_pos_key(pos) for pos in word_types} if word_types is not None else None
    return {
        pos: rule
        for pos, rule in _RULES.get(_language(code), {}).items()
        if wanted is None or pos in wanted
    }


def word_details(code: str | None, pos: str, raw: object) -> dict[str, str] | None:
    """Also accept named fields on revalidation of stored output."""
    rule = rule_for(code, pos)
    fields = rule.fields
    if not fields:
        return None
    if isinstance(raw, dict):
        marker = raw.get("number")
        if isinstance(marker, str) and marker in rule.number_forms:
            fields = rule.number_forms[marker]
        raw = [raw.get(key) for key in fields]
    if not isinstance(raw, list) or len(raw) != len(fields):
        return None
    if any(
        not isinstance(v, str) or not v.isprintable() or not 1 <= len(v.strip()) <= 48
        for v in raw
    ):
        return None
    values = [v.strip() for v in raw]
    if rule.choices and any(v not in rule.choices for v in values):
        return None
    if any(
        not any(char.isalpha() for char in v) or any(c in v for c in "/,;|")
        for v in values
    ):
        return None
    if any(v.casefold() in {"null", "none", "unknown"} for v in values):
        return None
    fields = rule.number_forms.get(values[-1], fields)
    if rule.single_words and any(
        not value.isalpha() for key, value in zip(fields, values) if key != "number"
    ):
        return None
    return dict(zip(fields, values))


@dataclass(frozen=True)
class VariantNote:
    rule: Variant
    text: str


def variant_note(code: str, word: dict) -> VariantNote | None:
    variant = variant_for(code, word.get("pos") or "", word.get("variant_kind"))
    text = word.get("variant_text")
    return VariantNote(variant, text) if variant and variant.note and text else None
