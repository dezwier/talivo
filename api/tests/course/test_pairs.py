"""Course pairs: stems, busiest first, run limits and language names."""
import pytest
from factories import ensure_lang, make_user
from sqlmodel import Session

from app.core.database import engine
from app.services.course_service.pairs import (
    CoursePair,
    language_name,
    list_user_language_pairs,
    normalize_max_per_run,
    order_pairs_by_busyness,
    parse_pair_stem,
    rank_pairs_by_busyness,
    user_counts_by_pair,
)
from app.services.pair_rank import pair_reach


def test_order_pairs_by_busyness_user_counts_then_stem():
    en_it = CoursePair(native="en", learning="it")
    nl_it = CoursePair(native="nl", learning="it")
    jp_it = CoursePair(native="jp", learning="it")
    fr_it = CoursePair(native="fr", learning="it")
    ordered = order_pairs_by_busyness(
        [jp_it, en_it, nl_it, fr_it],
        user_counts={"nl-it": 5, "en-it": 1, "fr-it": 1, "jp-it": 0},
    )
    assert [p.stem for p in ordered] == ["nl-it", "en-it", "fr-it", "jp-it"]


def test_order_pairs_by_busyness_breaks_a_user_tie_on_the_speakers_of_both():
    en_it = CoursePair(native="en", learning="it")
    fr_it = CoursePair(native="fr", learning="it")
    nl_it = CoursePair(native="nl", learning="it")
    it_nl = CoursePair(native="it", learning="nl")
    ordered = order_pairs_by_busyness(
        [it_nl, en_it, fr_it, nl_it],
        user_counts={"en-it": 1, "fr-it": 1, "it-nl": 1, "nl-it": 2},
        speakers={
            "en-it": pair_reach(68, 1500), "fr-it": pair_reach(68, 300), "nl-it": pair_reach(68, 25),
            "it-nl": pair_reach(25, 68),
        },
    )
    assert [p.stem for p in ordered] == ["nl-it", "en-it", "fr-it", "it-nl"]


def test_pair_reach_counts_both_languages_and_puts_unknown_last():
    million = 10**6
    fr_it, is_zh = pair_reach(80 * million, 300 * million), pair_reach(1200 * million, million // 3)
    assert fr_it > is_zh > pair_reach(1200 * million, 0)
    assert pair_reach(300, 80) > pair_reach(80, 300)  # one pair: the bigger language learnt first


def test_rank_and_list_user_pairs(client):
    with Session(engine) as session:
        for code, name in (("zq", "Test ZQ"), ("zr", "Test ZR"), ("zs", "Test ZS")):
            ensure_lang(session, code, name)
        make_user(session, lang_native="zs", lang_learning="zr")
        make_user(session, lang_native="zq", lang_learning="zr")
        make_user(session, lang_native="zq", lang_learning="zr")
        make_user(session, lang_native="zr", lang_learning="zq")
        make_user(session, lang_native="zq", lang_learning="zq")  # same language: not a pair
        make_user(session, lang_native="zq", lang_learning="xx")  # not in the languages table
        counts = user_counts_by_pair(session)
        assert counts["zq-zr"] == 2 and counts["zs-zr"] == 1 and "zq-zq" not in counts
        stems = {p.stem for p in list_user_language_pairs(session)}
        assert {"zq-zr", "zs-zr", "zr-zq"} <= stems and "zq-xx" not in stems
        ranked = rank_pairs_by_busyness(
            session, [parse_pair_stem(s) for s in ("zs-zr", "zr-zq", "zq-zr")]
        )
        assert [p.stem for p in ranked] == ["zq-zr", "zr-zq", "zs-zr"]
        assert rank_pairs_by_busyness(session, []) == []


def test_parse_pair_stem_accepts_native_learning():
    pair = parse_pair_stem(" EN-it ")
    assert pair == CoursePair(native="en", learning="it")
    assert pair.stem == "en-it"


@pytest.mark.parametrize("stem", ["it", "en_it", "en-it-nl", "e-it", "en-i", "e1-it", ""])
def test_parse_pair_stem_rejects_malformed(stem: str):
    with pytest.raises(ValueError, match="native"):
        parse_pair_stem(stem)


def test_normalize_max_per_run():
    assert normalize_max_per_run(None) == 50
    assert normalize_max_per_run(None, default=1) == 1
    assert normalize_max_per_run(7) == 7
    assert normalize_max_per_run(0) is None
    assert normalize_max_per_run(-3) is None


def test_language_name(client):
    with Session(engine) as session:
        ensure_lang(session, "zt", "Test ZT")
        assert language_name(session, "zt") == "Test ZT"
        with pytest.raises(ValueError, match="not in the languages table"):
            language_name(session, "q9")
