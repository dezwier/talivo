"""The theory_repetition job: once/drill for catalog cards that have none."""
from factories import ensure_lang
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import theory_repetition as job
from app.models.theory_card import TheoryCard
from app.services.course_service.repetition import (
    build_repetition_prompt,
    judgements_from_llm_payload,
)


def _card(session, name, *, native="en", learning="fr", cefr="A1", step=1, repetition=None, generation=1):
    session.add(TheoryCard(
        native_language_code=native, learning_language_code=learning, generation=generation, step=step,
        name=name, cefr=cefr, scope=f"teaches {name}", example="Je suis.", catalog_llm_model="m",
        repetition=repetition,
    ))


def _seed():
    with Session(engine) as session:
        for code, name in (("en", "English"), ("fr", "French"), ("lt", "Lithuanian"), ("nl", "Dutch")):
            ensure_lang(session, code, name)
        _card(session, "morphology.etre.present", step=1)
        _card(session, "phonology.vowels.u", step=2)
        _card(session, "syntax.negation.ne_pas", step=3, repetition="once")  # judged already
        _card(session, "morphology.avoir.present", step=4)  # the answer leaves it out
        _card(session, "morphology.passe_compose.avoir", cefr="A2", step=101)
        _card(session, "syntax.questions.est_ce_que", native="nl", step=1)
        _card(session, "morphology.but_i.present", learning="lt", step=1)
        session.commit()


def _rows():
    with Session(engine) as session:
        return {(c.native_language_code, c.learning_language_code, c.name): c.repetition
                for c in session.exec(select(TheoryCard)).all()}


def test_prompt_and_answer():
    card = TheoryCard(native_language_code="en", learning_language_code="fr", generation=1, step=1,
                      name="morphology.etre.present", cefr="A1", scope="être: je suis", example="Je suis.",
                      catalog_llm_model="m")
    prompt = build_repetition_prompt(native_name="English", learning_name="French", level="A1", cards=[card])
    for text in ("A1 cards of a French course for speakers of English", "speakers of English get wrong",
                 "morphology.etre.present | être: je suis | Je suis.", '"repetition":"once"'):
        assert text in prompt
    assert "{" + "native_name}" not in prompt and "{cards}" not in prompt
    assert judgements_from_llm_payload(
        {"cards": [{"name": " a.b ", "repetition": "Drill"}, {"name": "c.d", "repetition": "often"}, "junk"]}
    ) == {"a.b": "drill"}
    assert judgements_from_llm_payload({"a.b": "once"}) == {"a.b": "once"}


def test_job_judges_only_the_chosen_cards_without_one(monkeypatch):
    _seed()
    asked = []

    def fake(*, prompt, log_context, **_kw):
        asked.append(log_context)
        if log_context.endswith(":A2"):
            raise RuntimeError("model down")
        return {"cards": [{"name": "morphology.etre.present", "repetition": "drill"},
                          {"name": "phonology.vowels.u", "repetition": "once"},
                          {"name": "syntax.negation.ne_pas", "repetition": "drill"},
                          {"name": "syntax.questions.est_ce_que", "repetition": "once"}]}, {}

    monkeypatch.setattr(job, "call_llm_json", fake)
    assert job.run_repetition_job(learning="fr") == 1  # the A2 level failed
    assert sorted(asked) == ["theory_repetition:en-fr:1:A1", "theory_repetition:en-fr:1:A2",
                             "theory_repetition:nl-fr:1:A1"]
    assert _rows() == {
        ("en", "fr", "morphology.etre.present"): "drill",
        ("en", "fr", "phonology.vowels.u"): "once",
        ("en", "fr", "syntax.negation.ne_pas"): "once",  # never asked again
        ("en", "fr", "morphology.avoir.present"): None,  # left out: asked on the next run
        ("en", "fr", "morphology.passe_compose.avoir"): None,  # its level failed
        ("nl", "fr", "syntax.questions.est_ce_que"): "once",
        ("en", "lt", "morphology.but_i.present"): None,  # not French
    }


def test_job_with_pairs_and_dry_run_and_nothing_to_do(monkeypatch):
    _seed()
    calls = []
    monkeypatch.setattr(job, "call_llm_json", lambda **kw: calls.append(kw) or ({}, {}))
    assert job.run_repetition_job(pairs=["nl-fr"], dry_run=True) == 0
    assert calls == []
    assert job.run_repetition_job(pairs=["nl-fr"]) == 0
    assert [c["log_context"] for c in calls] == ["theory_repetition:nl-fr:1:A1"]
    assert job.run_repetition_job(pairs=["xx-yy-zz"]) == 1
    calls.clear()
    assert job.run_repetition_job(pairs=["de-fr"]) == 0  # no such cards: nothing called
    assert calls == []
