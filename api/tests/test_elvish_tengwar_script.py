"""Elvish has two scripts: Latin (default) and Tengwar, which follows the Latin text."""

import importlib.util
from pathlib import Path

from factories import ensure_script, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, LanguageScript, Lemma, LemmaScript, Script
from app.services.lemma_service.script import (
    build_script_prompt_metadata,
    upsert_lemma_scripts,
    validate_and_collect_script_texts,
)

_PATH = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "200_elvish_tengwar_script.py"
_spec = importlib.util.spec_from_file_location("migration_200", _PATH)
migration = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(migration)


def _elvish_word(session: Session, user_id: int, term: str) -> Lemma:
    latin = ensure_script(session, "ev", code="latin")
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.flush()
    lemma = Lemma(concept_id=concept.id, language_code="ev")
    session.add(lemma)
    session.flush()
    session.add(LemmaScript(lemma_id=lemma.id, script_id=latin, text=term))
    session.commit()
    return lemma


def _texts(session: Session, lemma_id: int) -> dict[str, str]:
    rows = session.exec(
        select(Script.code, LemmaScript.text)
        .join(LemmaScript, LemmaScript.script_id == Script.id)
        .where(LemmaScript.lemma_id == lemma_id)
    ).all()
    return {code: text for code, text in rows}


def test_migration_adds_tengwar_after_latin_and_copies_every_word():
    user = make_user(prefix="elf")
    with Session(engine) as session:
        lemma = _elvish_word(session, user.id, "Mellon")
        migration.add_tengwar(session.connection())
        migration.add_tengwar(session.connection())  # again: nothing twice
        session.commit()
        assert _texts(session, lemma.id) == {"latin": "Mellon", "tengwar": "Mellon"}
        tengwar = session.exec(select(Script).where(Script.code == "tengwar")).one()
        link = session.get(LanguageScript, ("ev", tengwar.id))
        latin = session.exec(
            select(LanguageScript).where(LanguageScript.language_code == "ev", LanguageScript.is_default == True)  # noqa: E712
        ).one()
        assert not link.is_default and not link.is_pronunciation
        assert link.learning_order > latin.learning_order

        # Tengwar is not asked of the model, and follows Latin when a word is written.
        assert [m["script_code"] for m in build_script_prompt_metadata(session, "ev")] == ["latin"]
        texts, default = validate_and_collect_script_texts(
            session, "ev", {"scripts": {"latin": "galadh", "tengwar": "x"}}
        )
        assert texts == {"latin": "Galadh"} and default == "latin"
        upsert_lemma_scripts(session, lemma.id, texts)
        session.commit()
        assert _texts(session, lemma.id) == {"latin": "Galadh", "tengwar": "Galadh"}

        migration.remove_tengwar(session.connection())
        session.commit()
        assert _texts(session, lemma.id) == {"latin": "Galadh"}
        assert session.exec(select(Script).where(Script.code == "tengwar")).first() is None


def test_a_language_without_tengwar_gets_no_tengwar_row():
    user = make_user(prefix="dutch")
    with Session(engine) as session:
        latin = ensure_script(session, "nl", code="latin")
        concept = Concept(user_id=user.id, term="kat")
        session.add(concept)
        session.flush()
        lemma = Lemma(concept_id=concept.id, language_code="nl")
        session.add(lemma)
        session.flush()
        upsert_lemma_scripts(session, lemma.id, {"latin": "Kat"})
        session.commit()
        assert latin and _texts(session, lemma.id) == {"latin": "Kat"}


def test_a_tengwar_card_is_never_typed():
    from app.models.enums import ExerciseType
    from app.services.exercise_service.service import generate_exercises

    def concept(cid, script):
        return {"id": cid, "leitner_bin": 2, "learning_lemma": {"script_code": script}}

    concepts = [concept(1, "tengwar"), concept(2, "latin")]
    review = {e["concept"]["id"]: e["type"] for e in generate_exercises(concepts, card_mode="learned")}
    assert review == {1: ExerciseType.SWIPE_EXERCISE.value, 2: ExerciseType.CLOSE_EXERCISE.value}

    writing = {ExerciseType.SCAFFOLD_FROM_IMAGE.value, ExerciseType.CLOSE_EXERCISE.value}
    config = [{"types": [t], "per_concept": True, "parameters": None} for t in sorted(writing)]
    new = generate_exercises(concepts, card_mode="new", config_exercises=config)
    assert {e["type"] for e in new if e["concept"]["id"] == 1} == {ExerciseType.SWIPE_EXERCISE.value}
    assert {e["type"] for e in new if e["concept"]["id"] == 2} == writing
    assert len({e["id"] for e in new}) == 4
