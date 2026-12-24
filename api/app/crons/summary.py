"""A short note on the scheduled run in progress (counts, language pairs), shown when hovering the
run in the admin's Ops page. The scheduler takes it when the job ends (lfd-jobs `summary=`)."""
from __future__ import annotations

from collections.abc import Iterable, Mapping
from contextvars import ContextVar
from typing import Optional

SUMMARY_MAX_CHARS = 2000

_current_summary: ContextVar[Optional[str]] = ContextVar("cron_run_summary", default=None)


def set_run_summary(*parts: str | None) -> None:
    """Record the note for the cron run in progress: the non-empty lines of `parts`."""
    lines = [line.strip() for part in parts if part is not None for line in str(part).splitlines() if line.strip()]
    joined = "\n".join(lines)
    _current_summary.set(joined[:SUMMARY_MAX_CHARS] if joined else None)


def take_run_summary() -> Optional[str]:
    text = _current_summary.get()
    _current_summary.set(None)
    return text


TABLE_HEADER = ("Topic", "Language", "Made", "Failed", "Model")
TABLE_MAX_ROWS = 25


class RunBreakdown:
    """What a prefill made and failed, per topic and language, with the model that made it: a
    table in the run's note (tab-separated lines, the header first), which the admin's Ops page
    shows as a table. Items are counted by a key (a concept id, a lemma id, a topic name) that
    `table` turns into topic names at the end, so a run looks topics up once."""

    def __init__(self, model: str) -> None:
        self.model = model
        self._counts: dict[tuple[object, str], list[int]] = {}

    def add(self, key: object, language: str, ok: bool, n: int = 1) -> None:
        self._counts.setdefault((key, language), [0, 0])[0 if ok else 1] += n

    def keys(self) -> set[object]:
        return {key for key, _language in self._counts}

    def table(self, topics: Mapping[object, str] | None = None) -> Optional[str]:
        """The table, topics in level order then languages by size; past `TABLE_MAX_ROWS` rows
        the rest is one "+N more" row. None when nothing was counted."""
        from app.crons.topic_filter import topic_level_key

        rows: dict[tuple[str, str], list[int]] = {}
        for (key, language), (made, failed) in self._counts.items():
            topic = (topics or {}).get(key) or (key if isinstance(key, str) else "no topic")
            row = rows.setdefault((topic, language or "—"), [0, 0])
            row[0] += made
            row[1] += failed
        if not rows:
            return None
        ordered = sorted(rows.items(), key=lambda r: (topic_level_key(r[0][0]), -sum(r[1]), r[0][1]))
        shown, rest = ordered[:TABLE_MAX_ROWS], ordered[TABLE_MAX_ROWS:]
        lines = ["\t".join(TABLE_HEADER)]
        lines += [f"{topic}\t{language}\t{made}\t{failed}\t{self.model}" for (topic, language), (made, failed) in shown]
        if rest:
            made, failed = (sum(r[1][i] for r in rest) for i in (0, 1))
            lines.append(f"+{len(rest)} more\t—\t{made}\t{failed}\t{self.model}")
        return "\n".join(lines)


def concept_topics(concept_ids: Iterable[object]) -> dict[object, str]:
    """Each concept's lowest topic (A1.1 Vocab before A1.2 Vocab), read in a session of its own;
    a concept without one is left out. A failed read gives {} (the note then says "no topic")."""
    from sqlalchemy import select
    from sqlalchemy.exc import SQLAlchemyError
    from sqlmodel import Session

    from app.core.database import engine
    from app.crons.topic_filter import topic_level_key
    from app.models.concept_topic import ConceptTopic
    from app.models.topic import Topic

    ids = sorted({int(i) for i in concept_ids if isinstance(i, int)})
    names: dict[object, str] = {}
    try:
        with Session(engine) as session:
            for at in range(0, len(ids), 500):
                found = session.execute(
                    select(ConceptTopic.concept_id, Topic.name)
                    .join(Topic, ConceptTopic.topic_id == Topic.id)
                    .where(ConceptTopic.concept_id.in_(ids[at:at + 500]))
                ).all()
                for concept_id, name in found:
                    if name and (concept_id not in names or topic_level_key(name) < topic_level_key(names[concept_id])):
                        names[int(concept_id)] = name
    except SQLAlchemyError:  # the note is not worth failing the run for
        return {}
    return names


def lemma_topics(lemma_ids: Iterable[object]) -> dict[object, str]:
    """Each lemma's topic: the lowest topic of its concept (`concept_topics`)."""
    from sqlalchemy import select
    from sqlalchemy.exc import SQLAlchemyError
    from sqlmodel import Session

    from app.core.database import engine
    from app.models.lemma import Lemma

    ids = sorted({int(i) for i in lemma_ids if isinstance(i, int)})
    concepts: dict[int, int] = {}
    try:
        with Session(engine) as session:
            for at in range(0, len(ids), 500):
                found = session.execute(select(Lemma.id, Lemma.concept_id).where(Lemma.id.in_(ids[at:at + 500]))).all()
                concepts.update({int(lemma_id): int(concept_id) for lemma_id, concept_id in found if concept_id is not None})
    except SQLAlchemyError:
        return {}
    by_concept = concept_topics(concepts.values())
    return {lemma_id: by_concept[concept_id] for lemma_id, concept_id in concepts.items() if concept_id in by_concept}
