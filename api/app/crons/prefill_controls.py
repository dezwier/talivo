"""Shared hooks for admin-triggered prefill runs."""

from __future__ import annotations

import sys
from dataclasses import dataclass
from typing import Any, Callable, Iterable, Optional, Sequence, TypeVar

T = TypeVar("T")


@dataclass
class PrefillRunContext:
    should_cancel: Optional[Callable[[], bool]] = None
    log_line: Optional[Callable[[str], None]] = None

    def cancelled(self) -> bool:
        return bool(self.should_cancel and self.should_cancel())

    def emit(self, message: str) -> None:
        text = message if message.endswith("\n") else f"{message}\n"
        line = text.rstrip("\n")
        if self.log_line is not None:
            self.log_line(line)
        else:
            sys.stdout.write(text)
            sys.stdout.flush()

    def print(self, *args: object, sep: str = " ", end: str = "\n") -> None:
        message = sep.join(str(arg) for arg in args)
        if end:
            self.emit(message if message.endswith("\n") else message + end.rstrip("\n"))
        elif self.log_line is not None:
            self.log_line(message)


def filter_by_concept_allowlist(
    rows: Sequence[T],
    allowlist: set[int] | None,
    concept_id_at: Callable[[T], int],
) -> list[T]:
    if allowlist is None:
        return list(rows)
    return [row for row in rows if concept_id_at(row) in allowlist]


def filter_pairs_by_concept_allowlist(
    rows: Sequence[tuple[Any, ...]],
    allowlist: set[int] | None,
    *,
    concept_id_index: int = 0,
) -> list[tuple[Any, ...]]:
    if allowlist is None:
        return list(rows)
    return [row for row in rows if int(row[concept_id_index]) in allowlist]


def filter_lemma_rows_by_concept_allowlist(
    session: Any,
    rows: Sequence[tuple[Any, ...]],
    allowlist: set[int] | None,
    *,
    lemma_id_index: int = 0,
) -> list[tuple[Any, ...]]:
    """Filter grammar-breakdown rows (lemma_id, …) by parent concept allowlist."""
    if allowlist is None:
        return list(rows)
    if not rows:
        return []
    from sqlalchemy import select

    from app.models.lemma import Lemma

    lemma_ids = {int(row[lemma_id_index]) for row in rows}
    if not lemma_ids:
        return []
    concept_by_lemma = {
        int(lemma_id): int(concept_id)
        for lemma_id, concept_id in session.exec(
            select(Lemma.id, Lemma.concept_id).where(Lemma.id.in_(lemma_ids))
        ).all()
        if lemma_id is not None and concept_id is not None
    }
    return [
        row
        for row in rows
        if concept_by_lemma.get(int(row[lemma_id_index])) in allowlist
    ]
