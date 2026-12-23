"""
Parse and check the content of a theory card against the limits (when a card is made), and read
stored content by its shape only (when it is shown: old cards have no key, fewer examples).
"""
import logging
from typing import Any, Optional

from pydantic import ValidationError

from app.schemas.course import TheoryCardContent, TheoryExample, TheoryTable
from app.services.course_service import limits

logger = logging.getLogger(__name__)


class CardContentError(ValueError):
    """Card content that breaks a limit; ``problems`` lists every one."""

    def __init__(self, problems: list[str]):
        super().__init__("; ".join(problems))
        self.problems = problems


def front_chars(content: TheoryCardContent) -> int:
    """Characters on the front: title, key, rule, table cells (the examples are on the back)."""
    total = len(content.title) + len(content.key or "") + len(content.rule)
    if content.table:
        total += sum(len(cell) for cell in content.table.header)
        total += sum(len(cell) for row in content.table.rows for cell in row)
    return total


def _text(data: dict, key: str, problems: list[str], most: int) -> str:
    value = data.get(key)
    if not isinstance(value, str) or not value.strip():
        problems.append(f"{key} is missing")
        return ""
    if len(value) > most:
        problems.append(f"{key} is {len(value)} characters (at most {most})")
    return value


def _table(raw: Any, problems: list[str]) -> TheoryTable | None:
    if not isinstance(raw, dict):
        problems.append("table must be an object with header and rows")
        return None
    header, rows = raw.get("header"), raw.get("rows")
    if not isinstance(header, list) or not isinstance(rows, list):
        problems.append("table needs a header list and a rows list")
        return None
    if not all(isinstance(r, list) for r in rows) or not all(isinstance(c, str) for c in header):
        problems.append("table cells must be strings")
        return None
    if not all(isinstance(c, str) for r in rows for c in r):
        problems.append("table cells must be strings")
        return None
    low, high = limits.TABLE_COLUMNS
    if not low <= len(header) <= high:
        problems.append(f"table has {len(header)} columns (from {low} to {high})")
    if not limits.TABLE_ROWS_MIN <= len(rows) <= limits.TABLE_ROWS_MAX:
        problems.append(
            f"table has {len(rows)} rows (from {limits.TABLE_ROWS_MIN} to {limits.TABLE_ROWS_MAX}; "
            "add a row that teaches something more, or give no table when no forms contrast)"
        )
    if any(len(r) != len(header) for r in rows):
        problems.append("every table row needs one cell per header column")
    for cell in header + [c for r in rows for c in r]:
        shown = len(cell.replace("`", ""))  # the app shows a cell without its backticks
        if shown > limits.TABLE_CELL_MAX:
            problems.append(
                f"table cell '{cell}' is {shown} characters (at most {limits.TABLE_CELL_MAX}; a cell is a "
                "form or a few words, never a sentence: drop the subject and keep only what changes "
                "('from Milan', not 'You're from Milan'), or give no table when the forms need a sentence)"
            )
    return TheoryTable(header=header, rows=rows)


def _key(data: dict, problems: list[str]) -> str:
    key = _text(data, "key", problems, limits.KEY_MAX)
    if "`" in key:
        problems.append("key has backticks (write the forms bare: `esu` is wrong, esu is right)")
    return key


def _examples(raw: Any, problems: list[str]) -> list[TheoryExample]:
    if not isinstance(raw, list):
        problems.append("examples must be a list")
        return []
    low, high = limits.EXAMPLES
    if not low <= len(raw) <= high:
        problems.append(f"{len(raw)} examples (from {low} to {high})")
    out: list[TheoryExample] = []
    for item in raw:
        if not isinstance(item, dict):
            problems.append("an example must be an object with text and translation")
            continue
        text = _text(item, "text", problems, limits.EXAMPLE_TEXT_MAX)
        translation = _text(item, "translation", problems, limits.EXAMPLE_TRANSLATION_MAX)
        out.append(TheoryExample(text=text, translation=translation))
    return out


def parse_card_content(data: object) -> TheoryCardContent:
    """Check ``data`` against the limits, raising one error with every problem."""
    if not isinstance(data, dict):
        raise CardContentError(["card content must be an object"])
    problems: list[str] = []
    title = _text(data, "title", problems, limits.TITLE_MAX)
    if "`" in title:
        problems.append("title has backticks (plain text: write the forms bare)")
    key = _key(data, problems)
    rule = _text(data, "rule", problems, limits.RULE_MAX)
    table = _table(data["table"], problems) if data.get("table") else None
    examples = _examples(data.get("examples") or [], problems)
    words = data.get("words") or []
    if not isinstance(words, list) or not all(isinstance(w, str) for w in words):
        problems.append("words must be a list of strings")
        words = []
    content = TheoryCardContent(
        title=title, key=key, rule=rule, table=table, examples=examples,
        audio=bool(data.get("audio", False)), words=words,
    )
    chars = front_chars(content)
    if chars > limits.FRONT_CHARS_MAX:
        problems.append(f"front text is {chars} characters (at most {limits.FRONT_CHARS_MAX})")
    if problems:
        raise CardContentError(problems)
    return content


def stored_content(card_id: Optional[int], data: object) -> Optional[TheoryCardContent]:
    """A stored card's content checked by shape only (today's limits are for making a card, so a
    tighter limit never hides a card); None without content or with content of a broken shape."""
    if data is None:
        return None
    try:
        return TheoryCardContent.model_validate(data)
    except ValidationError as exc:
        logger.warning("Theory card %s: stored content has a broken shape, shown as no card: %s", card_id, exc)
        return None
