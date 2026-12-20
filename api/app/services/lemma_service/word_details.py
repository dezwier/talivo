"""Short forms or classifications alongside POS. Rule order is display order."""

# Language -> target POS -> field name and generation instruction.
_RULES = {
    "lt": {
        "verb": {
            "present_3": "third-person present indicative",
            "past_3": "third-person simple past indicative (not habitual)",
        },
    },
}


def details_prompt(code: str) -> str | None:
    rules = _RULES.get(code)
    if not rules:
        return None
    cases = []
    for pos, fields in rules.items():
        shape = ", ".join(f'"{key}": "{label}"' for key, label in fields.items())
        cases.append(f'{{{shape}}} for {pos}')
    return '    "details": ' + ", ".join(cases) + " (exact headword, values only), otherwise omit"


def word_details(code: str | None, pos: str, raw: object) -> dict[str, str] | None:
    """Discard incomplete groups so e.g. a lone past form cannot look like the present."""
    fields = _RULES.get((code or "").lower(), {}).get(pos)
    if not fields or not isinstance(raw, dict):
        return None
    result = {}
    for key in fields:
        value = raw.get(key)
        if not isinstance(value, str) or not value.isprintable() or not 1 <= len(value.strip()) <= 48:
            return None
        result[key] = value.strip()
    return result
