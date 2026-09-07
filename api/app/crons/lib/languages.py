"""Language-name lookup for cron console output.

Lenient by design: an unknown code renders as its uppercased self so a report
still prints. Use the strict resolver in the catalog job when a missing
language must fail the run.
"""

from sqlmodel import Session

from app.models.models import Language

__all__ = ["language_name"]


def language_name(session: Session, code: str, cache: dict[str, str]) -> str:
    code = (code or "").strip().lower()
    if not code:
        return ""
    if code in cache:
        return cache[code]
    lang = session.get(Language, code)
    name = lang.name if lang else code.upper()
    cache[code] = name
    return name
