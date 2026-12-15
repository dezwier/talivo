"""Where a lesson sits in its course, for the lesson prompt.

A lesson is written on its own, but the learner reads the course in order (the app unlocks
lessons by step). So the prompt is told the lesson's place, the lessons on the same topic
before and after it, and its direct neighbours: what to build on, and what to leave to a
later lesson.
"""
from __future__ import annotations

from dataclasses import dataclass, field

from sqlmodel import Session, select

from app.models.grammar_catalog import GrammarCatalog

# At most this many lessons on each side (same topic first, then the direct neighbours).
MAX_EACH_SIDE = 10
NEIGHBOURS = 2


@dataclass(frozen=True)
class CourseLesson:
    step: int
    cefr: str
    name: str
    description: str


@dataclass(frozen=True)
class CourseContext:
    step: int | None = None
    total: int = 0
    before: list[CourseLesson] = field(default_factory=list)
    after: list[CourseLesson] = field(default_factory=list)


def _topic(name: str) -> str:
    """The first two name segments: morphology.noun for morphology.noun.accusative."""
    return ".".join(name.split(".")[:2])


def _pick(rows: list[GrammarCatalog], topic: str, near: list[GrammarCatalog]) -> list[CourseLesson]:
    same = [r for r in rows if _topic(r.name) == topic]
    chosen = {r.id: r for r in near}
    for r in same:
        if len(chosen) >= MAX_EACH_SIDE:
            break
        chosen.setdefault(r.id, r)
    return [
        CourseLesson(int(r.step or 0), str(r.cefr or ""), r.name, str(r.description or "").strip())
        for r in sorted(chosen.values(), key=lambda r: (r.step or 0, r.id or 0))
    ]


def course_context(session: Session, catalog: GrammarCatalog) -> CourseContext:
    """The lesson's place in its pair's course (the same catalog generation)."""
    rows = list(
        session.exec(
            select(GrammarCatalog)
            .where(
                GrammarCatalog.native_language_code == catalog.native_language_code,
                GrammarCatalog.learning_language_code == catalog.learning_language_code,
                GrammarCatalog.model == catalog.model,
            )
            .order_by(GrammarCatalog.step, GrammarCatalog.id)
        ).all()
    )
    if catalog.step is None:
        return CourseContext(total=len(rows))
    step = int(catalog.step)
    earlier = [r for r in rows if r.step is not None and r.step < step]
    later = [r for r in rows if r.step is not None and r.step > step]
    topic = _topic(catalog.name)
    # The closest lessons on the topic matter most: the latest before, the next after.
    before = _pick(list(reversed(earlier)), topic, earlier[-NEIGHBOURS:])
    after = _pick(later, topic, later[:NEIGHBOURS])
    return CourseContext(step=step, total=len(rows), before=before, after=after)


def format_lessons(lessons: list[CourseLesson]) -> str:
    return "\n".join(
        f"- {ls.step}. {ls.name} ({ls.cefr}): {ls.description}" if ls.description
        else f"- {ls.step}. {ls.name} ({ls.cefr})"
        for ls in lessons
    )
