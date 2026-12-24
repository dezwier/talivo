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
    assert len([d for decks in by_language.values() for d in decks]) == len(files)
    for decks in by_language.values():
        keys = [s.key for deck in decks for s in deck.symbols]
        assert len(keys) == len(set(keys))


def test_japanese_has_hiragana_then_katakana():
    assert content.has_symbols("jp") and content.has_symbols(" JP ")
    assert [d.deck for d in content.decks_for("jp")] == ["hiragana", "katakana"]
    ka = content.symbol("jp", "hiragana.ka")
    assert ka is not None and ka.symbol == "か" and ka.romanization == "ka" and not ka.silent
    assert content.symbol("jp", "hiragana.sokuon").silent
    assert content.symbol("jp", "hiragana.nope") is None


def test_language_without_files_has_no_symbols():
    assert not content.has_symbols("it")
    assert content.decks_for("it") == [] and content.symbol("it", "hiragana.ka") is None


def _deck(**changes):
    symbols = [{"key": "abc.a", "symbol": "a", "romanization": "a"}]
    return {
        "language": "xx", "deck": "abc", "order": 1, "name": "Abc", "script_code": "latin",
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
