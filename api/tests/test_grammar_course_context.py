"""The lesson prompt's course context: the lesson's place and its topic around it."""
from __future__ import annotations

from factories import ensure_lang
from sqlmodel import Session

from app.core.database import engine
from app.models.grammar_catalog import GrammarCatalog
from app.services.grammar_catalog_service.course_context import course_context

_NAMES = [
    "introduction.language.family",  # 1
    "morphology.noun.nominative",  # 2
    "syntax.negation.basic",  # 3
    "morphology.verb.present",  # 4
    "morphology.noun.accusative",  # 5  <- the lesson
    "syntax.word_order.basic",  # 6
    "pragmatics.politeness.forms",  # 7
    "morphology.verb.past",  # 8
    "morphology.noun.genitive",  # 9
]


def _course(session: Session, model: str = "gen-a") -> list[GrammarCatalog]:
    rows = [
        GrammarCatalog(
            native_language_code="nl", learning_language_code="lt", name=name, model=model,
            step=i, description=f"About {name}.", example="Labas.", cefr="A1",
        )
        for i, name in enumerate(_NAMES, start=1)
    ]
    session.add_all(rows)
    session.commit()
    return rows


def test_context_has_the_place_the_neighbours_and_the_topic(client):
    with Session(engine) as session:
        ensure_lang(session, "nl", "Dutch")
        ensure_lang(session, "lt", "Lithuanian")
        rows = _course(session)
        _course(session, model="gen-b")  # another generation of the pair stays out
        ctx = course_context(session, rows[4])

    assert (ctx.step, ctx.total) == (5, 9)
    # Direct neighbours (3, 4 before; 6, 7 after) and the noun lessons on either side.
    assert [ls.step for ls in ctx.before] == [2, 3, 4]
    assert [ls.step for ls in ctx.after] == [6, 7, 9]
    assert ctx.before[0].name == "morphology.noun.nominative"
    assert ctx.before[0].description == "About morphology.noun.nominative."
