"""The prompt, validator and card response use the same language and POS rules."""

import pytest

from app.schemas.lemma import LemmaResponse
from app.services.lemma_service.generation_context import LemmaGenerationContext
from app.services.lemma_service.service import validate_llm_lemma_data
from app.services.lemma_service.versions import overlay
from app.services.lemma_service.word_details import word_details
from app.services.prompt_service import (
    build_lemma_static_user_prefix,
    build_lemma_user_prompt,
)


def _prompt(pos, code="lt"):
    return build_lemma_user_prompt(
        LemmaGenerationContext(term="test", word_type=pos),
        code,
        scripts=[],
        has_gender=True,
    )


@pytest.mark.parametrize(
    ("pos", "forms", "expected"),
    [
        (
            "noun",
            ["šuns", "šunys"],
            {"genitive_singular": "šuns", "nominative_plural": "šunys"},
        ),
        (
            "noun",
            ["katės", "katės"],
            {"genitive_singular": "katės", "nominative_plural": "katės"},
        ),
        ("noun", ["durų", "dgs."], {"genitive_plural": "durų", "number": "dgs."}),
        ("noun", ["pieno", "vns."], {"genitive_singular": "pieno", "number": "vns."}),
        ("verb", ["valgo", "valgė"], {"present_3": "valgo", "past_3": "valgė"}),
        ("adjective", ["gera"], {"feminine": "gera"}),
        ("pronoun", ["manęs", "mane"], {"genitive": "manęs", "accusative": "mane"}),
    ],
)
def test_forms_keep_their_order_across_double_validation(pos, forms, expected):
    details = word_details("lt", pos, forms)
    assert details == expected
    assert list(details.values()) == forms
    assert word_details("lt", pos, details) == expected


def test_single_prompts_exclude_unrelated_rules():
    noun = _prompt("noun")
    assert "genitive singular" in noun and "dgs." in noun and "gender" in noun
    assert "present" not in noun and "perfective" not in noun and "formal" not in noun
    adjective = _prompt("adjective")
    assert "feminine nominative" in adjective and "variant" not in adjective
    assert "genitive" not in adjective and '"gender"' not in adjective
    pronoun = _prompt("pronoun")
    assert "accusative" in pronoun and "formal" in pronoun and "vehicle" not in pronoun
    assert "vehicle" in _prompt("modal verb") and "formal" in _prompt("exclamation")
    for pos in ("adverb", "adposition", "number", "conjunction", None):
        prompt = _prompt(pos)
        assert all(
            key not in prompt
            for key in ('"details"', '"variant"', '"article"', '"gender"')
        )
    assert "perfective" not in _prompt("verb", "en")
    assert "separable prefixes" in _prompt("verb", "nd")
    assert "separable prefixes" not in _prompt("noun", "nd")


def test_mixed_prefix_is_stable_and_only_includes_the_union():
    prompt = build_lemma_static_user_prefix(
        target_language="lt",
        scripts=[],
        entry_kind="word",
        word_types={"noun", "verb", "modal verb"},
    )
    assert prompt.count("3rd person present") == 1
    assert (
        "genitive singular" in prompt
        and "formal" not in prompt
        and "accusative" not in prompt
    )


def test_incompatible_metadata_is_discarded():
    for bad in (
        ["valgo"],
        ["valgo", ""],
        ["valgo", "past: valgė"],
        [1, 2],
        ["a", "b", "c"],
    ):
        assert word_details("lt", "verb", bad) is None
    data = validate_llm_lemma_data(
        {
            "entry_kind": "word",
            "description": "Dabar.",
            "scripts": {"latin": "dabar"},
            "lemma_word": {
                "pos": "adverb",
                "gender": "masculine",
                "details": ["a", "b"],
                "variant": {"kind": "perfective", "text": "test"},
            },
        },
        "lt",
    )
    assert all(
        data["lemma_word"][k] is None
        for k in ("gender", "variant_kind", "variant_text", "details")
    )


def test_response_placement_and_stale_variant():
    word = {"pos": "verb", "variant_kind": "perfective", "variant_text": "suvalgyti"}
    response = LemmaResponse(
        id=1,
        concept_id=1,
        language_code="lt",
        translation="Valgyti",
        entry_kind="word",
        lemma_word=word,
    )
    assert response.model_dump()["variant_in_breakdown"] is True
    response.lemma_word.variant_kind = "vehicle"
    assert response.model_dump()["variant_in_breakdown"] is False
    old = {"entry_kind": "word", "scripts": {"1": "Valgyti"}, "word": word}
    new = {**old, "word": {"pos": "verb"}}
    assert overlay(old, [new], new)["word"] == {
        "variant_kind": None,
        "variant_text": None,
    }


@pytest.mark.parametrize(
    ("code", "pos", "forms", "keys"),
    [
        ("us", "verb", ["wrote", "written"], ["past", "past_participle"]),
        ("af", "noun", ["kinders"], ["plural"]),
        ("fr", "adjective", ["belle"], ["feminine"]),
        (
            "de",
            "verb",
            ["geht", "ging", "ist gegangen"],
            ["present_3sg", "preterite_3sg", "past_participle"],
        ),
        ("nd", "verb", ["liep", "is gelopen"], ["past_singular", "past_participle"]),
        (
            "xl",
            "verb",
            ["hago", "hice", "hecho"],
            ["present_1sg", "preterite_1sg", "past_participle"],
        ),
        ("br", "noun", ["pães"], ["plural"]),
        ("it", "verb", ["faccio", "fatto"], ["present_1sg", "past_participle"]),
        ("ru", "noun", ["стола", "столы"], ["genitive_singular", "nominative_plural"]),
        ("hr", "verb", ["idem"], ["nonpast_1sg"]),
        ("pl", "verb", ["biorę", "bierze"], ["nonpast_1sg", "nonpast_3sg"]),
        ("be", "verb", ["пішу", "піша"], ["nonpast_1sg", "nonpast_3sg"]),
        ("sl", "noun", ["moža", "možje"], ["genitive_singular", "nominative_plural"]),
        ("bg", "verb", ["писах"], ["aorist_1sg"]),
        ("mk", "noun", ["градови"], ["plural"]),
        ("is", "verb", ["fer", "fór", "farið"], ["present_3sg", "past_3sg", "supine"]),
        ("lv", "verb", ["ēd", "ēda"], ["present_3", "past_3"]),
        ("el", "verb", ["έγραψα"], ["aorist_1sg"]),
        ("ro", "noun", ["case"], ["plural"]),
        ("la", "verb", ["fero", "tuli"], ["present_1sg", "perfect_1sg"]),
        ("la", "verb", ["loquor", "locutus sum"], ["present_1sg", "perfect_1sg"]),
        ("ag", "noun", ["λόγου"], ["genitive_singular"]),
        ("fi", "noun", ["veden", "vettä"], ["genitive_singular", "partitive_singular"]),
        ("ee", "verb", ["lugeda", "loen"], ["da_infinitive", "present_1sg"]),
        ("hu", "noun", ["házat", "házak"], ["accusative", "plural"]),
        ("sv", "noun", ["huset", "hus"], ["definite_singular", "plural"]),
        ("da", "verb", ["går", "gik", "gået"], ["present", "preterite", "past_participle"]),
        ("he", "verb", ["כתב", "כותב"], ["past_3ms", "present_ms"]),
        ("sw", "noun", ["watu"], ["plural"]),
        ("zu", "noun", ["abantu"], ["plural"]),
        ("eg", "verb", ["بيكتب"], ["present_3ms"]),
        ("ae", "verb", ["يكتب"], ["present_3ms"]),
        ("ca", "verb", ["faig", "fet"], ["present_1sg", "past_participle"]),
        ("ur", "noun", ["لڑکے"], ["direct_plural"]),
        ("fa", "verb", ["رو"], ["present_stem"]),
        ("ps", "noun", ["پیشوګانې"], ["plural"]),
        ("cy", "verb", ["arhosais"], ["preterite_1sg"]),
        ("ga", "verb", ["briseadh", "briste"], ["verbal_noun", "verbal_adjective"]),
        ("gd", "noun", ["coin", "coin"], ["genitive_singular", "nominative_plural"]),
        ("mt", "noun", ["kotba"], ["plural"]),
        ("on", "verb", ["ferr", "fór", "farit"], ["present_3sg", "past_3sg", "supine"]),
        (
            "oe",
            "verb",
            ["dranc", "druncon", "druncen"],
            ["past_3sg", "past_plural", "past_participle"],
        ),
        ("cu", "verb", ["nesǫ", "neseši"], ["present_1sg", "present_2sg"]),
        ("sa", "verb", ["pā", "pīta"], ["root", "past_participle"]),
        ("pi", "verb", ["gam", "gata"], ["root", "past_participle"]),
        ("bh", "verb", ["יִכְתֹּב"], ["imperfect_3ms"]),
        (
            "ka",
            "verb",
            ["აკეთებს", "გააკეთებს", "გააკეთა"],
            ["present_3sg", "future_3sg", "aorist_3sg"],
        ),
        ("sq", "verb", ["bëra", "bërë"], ["aorist_1sg", "participle"]),
        ("hy", "verb", ["տեսավ"], ["aorist_3sg"]),
        ("am", "verb", ["ይበላል"], ["imperfect_3ms"]),
        ("ti", "verb", ["ይበልዕ"], ["imperfect_3ms"]),
        ("no", "noun", ["huset", "hus"], ["definite_singular", "plural"]),
        ("eu", "verb", ["aurkitzen", "aurkituko"], ["imperfective_participle", "future_participle"]),
        ("ha", "noun", ["karnuka"], ["plural"]),
        ("so", "noun", ["buugaag"], ["plural"]),
        ("ta", "verb", ["வந்து"], ["past_participle"]),
        ("ml", "verb", ["വന്ന്"], ["past_participle"]),
        ("si", "verb", ["ගියා"], ["past"]),
        ("mr", "noun", ["कुत्रे"], ["direct_plural"]),
        ("mk", "verb", ["дошол"], ["l_form"]),
        ("hk", "noun", ["go3"], ["classifier"]),
        ("wu", "noun", ["只"], ["classifier"]),
        ("th", "noun", ["ตัว"], ["classifier"]),
        ("vi", "noun", ["con"], ["classifier"]),
        ("my", "noun", ["ကောင်"], ["classifier"]),
        ("lo", "noun", ["ໂຕ"], ["classifier"]),
        ("km", "noun", ["ក្បាល"], ["classifier"]),
        ("bo", "verb", ["བྱས", "བྱ"], ["past", "future"]),
        ("mi", "verb", ["kainga"], ["passive"]),
        ("sd", "noun", ["ٻليون"], ["direct_plural"]),
        ("ar", "verb", ["يكتب"], ["imperfect_3ms"]),
        ("pd", "verb", ["بكتب"], ["present_3ms"]),
        ("jp", "verb", ["一段"], ["class"]),
        ("ko", "verb", ["가요"], ["polite_present"]),
        ("zh", "noun", ["本"], ["classifier"]),
        ("hi", "noun", ["लड़के"], ["direct_plural"]),
    ],
)
def test_regional_and_language_forms(code, pos, forms, keys):
    assert '"details"' in _prompt(pos, code)
    result = word_details(code, pos, forms)
    assert list(result) == keys
    assert word_details(code, pos, result) == result


def test_rejects_mislabeled_forms_and_cross_language_leaks():
    assert word_details("jp", "verb", ["godan"]) is None
    assert word_details("jp", "adjective", ["五段"]) is None
    assert word_details("en", "verb", ["went / gone", "gone"]) is None
    assert "五段" not in _prompt("adjective", "jp")
    assert "Palestinian" not in _prompt("verb", "ar")
    assert "neuter" in _prompt("noun", "gu") and '"details"' not in _prompt("noun", "gu")
    assert "Egyptian" in _prompt("verb", "eg") and "Palestinian" not in _prompt("verb", "eg")
    assert "hat or ist" in _prompt("verb", "de") and "heeft or is" in _prompt("verb", "nd")
    for code in ("be", "bg", "sl", "mk"):
        assert "perfective" in _prompt("verb", code) and "feminine" in _prompt("noun", code)
    assert "simple past" not in _prompt("noun", "en")
    assert "irregular plural" not in _prompt("verb", "us")


def test_registry_schemas_are_consistent():
    from app.models.enums import LemmaWordVariantKind
    from app.services.lemma_service.word_details import _BASE, _RULES

    for code, rules in _RULES.items():
        assert code not in _BASE
        for pos, rule in rules.items():
            assert bool(rule.fields) == bool(rule.forms)
            assert len(rule.fields) == len(set(rule.fields))
            assert all(
                len(fields) == len(rule.fields) for fields in rule.number_forms.values()
            )
            assert all(LemmaWordVariantKind(v.kind) for v in rule.variants)
            assert ('"details"' in _prompt(pos, code)) == bool(rule.fields)
    assert set(_BASE.values()) <= _RULES.keys()
