"""Grammar catalog CEFR lookup helpers."""

from typing import List

from sqlmodel import select

from app.models.grammar_catalog import GrammarCatalog


def fetch_cefr_by_grammar_catalog_ids(
    session,
    catalog_ids: List[int],
) -> dict[int, str]:
    """Map grammar_catalog.id -> CEFR label (e.g. B1) for tag badge coloring."""
    if not catalog_ids:
        return {}
    rows = session.exec(
        select(GrammarCatalog.id, GrammarCatalog.cefr).where(
            GrammarCatalog.id.in_(catalog_ids)  # type: ignore[arg-type]
        )
    ).all()
    out: dict[int, str] = {}
    for row in rows:
        gid = row.id
        if gid is None:
            continue
        out[int(gid)] = str(row.cefr or "").strip()
    return out
