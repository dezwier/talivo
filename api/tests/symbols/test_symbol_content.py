"""The symbol content files: every shipped file loads, and a bad one is refused."""
import json

import pytest

from app.services.symbol_service import content


def test_every_shipped_file_loads_and_is_valid():
    files = sorted(content.CONTENT_DIR.glob("*.json"))
    assert files
    for path in files:
        deck = content.load_deck(path)
        assert deck.symbols and all(s.key.startswith(f"{deck.deck}.") for s in deck.symbols)
    by_language = content.load_all()
    shared = sum(len(content.load_deck(path).also_for) for path in files)
    assert len([d for decks in by_language.values() for d in decks]) == len(files) + shared
    for decks in by_language.values():
        keys = [s.key for deck in decks for s in deck.symbols]
        assert len(keys) == len(set(keys))


def test_japanese_has_hiragana_then_katakana():
    """Each as three decks, as they are taught: the basic sounds, the voiced ones (dakuten and
    handakuten, with the small っ), then the combined ones (yōon)."""
    assert content.has_symbols("jp") and content.has_symbols(" JP ")
    assert [d.deck for d in content.decks_for("jp")] == [
        "hiragana", "hiragana_voiced", "hiragana_combined", "katakana", "katakana_voiced", "katakana_combined",
    ]
    sizes = {d.deck: sum(len(g.symbols) for g in d.groups) for d in content.decks_for("jp")}
    assert sizes["hiragana"] == sizes["katakana"] == 46 and sizes["hiragana_combined"] == 33
    assert content.symbol("jp", "hiragana_voiced.ga").symbol == "が"
    assert content.symbol("jp", "katakana_combined.kya").symbol == "キャ"
    ka = content.symbol("jp", "hiragana.ka")
    assert ka is not None and ka.symbol == "か" and ka.romanization == "ka" and not ka.silent
    assert content.symbol("jp", "hiragana_voiced.sokuon").silent
    assert content.symbol("jp", "hiragana.nope") is None


def test_language_without_files_has_no_symbols():
    assert not content.has_symbols("it")
    assert content.decks_for("it") == [] and content.symbol("it", "hiragana.ka") is None


def _deck(**changes):
    symbols = [{"key": "abc.a", "symbol": "a", "romanization": "a"}]
    return {
        "language": "xx", "deck": "abc", "order": 1, "name": "Abc", "script_code": "hiragana",
        "example_script": "latin", "groups": [{"key": "a", "kind": "basic", "symbols": symbols}],
        **changes,
    }


def _write(directory, name, deck):
    (directory / f"{name}.json").write_text(json.dumps(deck), encoding="utf-8")


def test_valid_files_are_ordered_by_order(tmp_path):
    second = _deck(deck="def", order=2)
    second["groups"][0]["symbols"] = [{"key": "def.a", "symbol": "d", "romanization": "d"}]
    _write(tmp_path, "xx_def", second)
    _write(tmp_path, "xx_abc", _deck(order=3))
    assert [d.deck for d in content.load_all(tmp_path)["xx"]] == ["def", "abc"]


@pytest.mark.parametrize("name,deck", [
    ("xx_abc", {k: v for k, v in _deck().items() if k != "order"}),  # a required field is missing
    ("xx_abc", _deck(groups=[])),
    ("xx_abc", _deck(groups=[{"key": "a", "kind": "basic", "symbols": [{"key": "abc.a", "symbol": "a"}]}])),
    ("xx_abc", _deck(typo=1)),
    ("xx_other", _deck()),  # the file name is not <language>_<deck>
    ("xx_abc", _deck(script_code="kanji")),  # not a live script in script_config
    ("xx_abc", _deck(script_code="runes")),
])
def test_invalid_file_is_refused(tmp_path, name, deck):
    _write(tmp_path, name, deck)
    with pytest.raises(ValueError):
        content.load_all(tmp_path)


def test_key_used_twice_in_a_language_is_refused(tmp_path):
    _write(tmp_path, "xx_abc", _deck())
    _write(tmp_path, "xx_def", _deck(deck="def", order=2))  # the same symbol key in another deck
    with pytest.raises(ValueError, match="abc.a"):
        content.load_all(tmp_path)


def test_a_deck_serves_the_languages_it_names(tmp_path):
    _write(tmp_path, "xx_abc", _deck(also_for=["yy"]))
    loaded = content.load_all(tmp_path)
    assert [d.deck for d in loaded["yy"]] == ["abc"] and loaded["yy"] == loaded["xx"]


def test_every_deck_is_sound():
    """What the app relies on: sounds a match can tell apart, one symbol a card,
    and nothing a card cannot draw."""
    for language, decks in content.load_all().items():
        for deck in decks:
            for s in deck.symbols:
                assert s.symbol.strip() == s.symbol and s.symbol, (language, s.key)
                assert s.symbol not in s.accept, (language, s.key)
            # Two symbols of a deck that sound the same need a label that tells them apart.
            sounds = [s.label or s.romanization for s in deck.symbols]
            twice = sorted({x for x in sounds if sounds.count(x) > 1})
            assert not twice, (language, deck.deck, twice)


def test_every_deck_language_is_in_script_config():
    """A deck's language is listed under its script, so its handwriting model was decided."""
    from app.script_config import SCRIPTS

    for language, decks in content.load_all().items():
        for deck in decks:
            assert language in SCRIPTS[deck.script_code].languages, (language, deck.script_code)


def test_cases_spoken_names_and_shared_decks():
    from app.script_config import handwriting_model
    from app.services.symbol_service import audio

    b = content.symbol("ru", "cyrillic.b")
    assert b.symbol == "б" and content.symbol("ru", "capitals.b").symbol == "Б"  # a case a deck
    assert [x.symbol for x in content.decks_for("ru")[1].symbols] == ["А", "Б", "Е", "Ё"]  # only another shape
    assert [d.name for d in content.decks_for("ru")] == ["Lowercase", "Capitals"]
    assert "К" in content.symbol("ru", "cyrillic.k").accept and "Б" not in b.accept  # same shape only
    assert audio.spoken_text("ru", "cyrillic.b") == "бэ"  # its name, not the bare letter
    assert audio.spoken_text("jp", "hiragana.ka") == "か"
    # The spoken varieties of Arabic learn the Standard deck.
    assert [d.deck for d in content.decks_for("eg")] == ["arabic", "start", "middle", "end", "harakat"]
    assert content.symbol("eg", "arabic.ba") is content.symbol("ar", "arabic.ba")
    assert handwriting_model("cyrillic", "sr") == "sr-Cyrl" and handwriting_model("greek", "ag") is None
    assert [d.deck for d in content.decks_for("hi")] == ["vowels", "consonants", "matras", "conjuncts"]


def test_joined_shapes_are_decks_of_their_own():
    """An Arabic-script letter at the start, in the middle and at the end of a word: traced only,
    spoken as the letter, with a word that has the letter in that place and marks where."""
    import unicodedata

    no_forward = set("اأإآدذرزوؤةىژڈڑےډړږۀںۍء")  # letters that do not join to the next one

    def place(text: str, mark: int) -> str:
        letters = [(i, c) for i, c in enumerate(text) if unicodedata.category(c) != "Mn" and c != "ـ"]
        n = [i for i, _ in letters].index(mark)
        c = letters[n][1]
        before = n > 0 and letters[n - 1][1] not in no_forward and c != "ء"
        after = n < len(letters) - 1 and c not in no_forward and letters[n + 1][1] != "ء"
        return "middle" if before and after else "start" if after else "end" if before else "alone"

    for language in ("ar", "fa", "ur", "ps"):
        decks = {d.deck: d for d in content.decks_for(language)}
        assert not decks["arabic"].trace_only
        for name in ("start", "middle", "end"):
            deck = decks[name]
            assert deck.trace_only and len(deck.symbols) >= 20
            for s in deck.symbols:
                letter = s.symbol.replace("ـ", "")
                assert s.symbol != letter and s.say and "ـ" not in s.say, (language, s.key)
                assert s.symbol.startswith("ـ") == (name != "start") and s.symbol.endswith("ـ") == (name != "end")
                if s.example:
                    mark = s.example.mark
                    assert s.example.text[mark : mark + len(letter)] == letter, (language, s.key)
                    assert place(s.example.text, mark) == name, (language, s.key, s.example.text)
    assert content.symbol("ar", "middle.ba").symbol == "ـبـ"
    assert content.symbol("ar", "start.alif") is None  # alif never joins to the next letter
    assert content.symbol("eg", "end.alif") is not None


def test_amharic_is_decks_of_letter_families():
    decks = content.decks_for("am")
    assert [d.deck for d in decks] == [f"fidel{n}" for n in range(1, 6)]  # common letters first
    assert [len(d.groups) for d in decks] == [6, 6, 6, 6, 10]
    assert all(len(g.symbols) == 7 for d in decks for g in d.groups)
    assert [s.symbol for s in decks[1].groups[0].symbols] == list("ለሉሊላሌልሎ")
    assert content.symbol("am", "fidel2.l4").romanization == "la"
