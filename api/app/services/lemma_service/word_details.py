"""Language × target POS rules for dictionary cards. No database or UI dependencies."""

from dataclasses import dataclass, field


@dataclass(frozen=True)
class Variant:
    kind: str
    instruction: str
    # When set, explain the saved pair on the back instead of showing it under the title.
    note: str = ""


@dataclass(frozen=True)
class WordRule:
    # Compact arrays in model output, named fields in storage/API, in display order.
    fields: tuple[str, ...] = ()
    forms: str = ""
    variants: tuple[Variant, ...] = ()
    convention: str = ""
    # A number marker in the final slot selects a different set of stored fields.
    number_forms: dict[str, tuple[str, ...]] = field(default_factory=dict)
    genders: tuple[str, ...] = ()
    single_words: bool = False
    choices: tuple[str, ...] = ()


_FEMININE = Variant(
    "feminine", "male person noun → female form of same word, never a different word"
)
_FORMAL = Variant(
    "formal", "informal → polite counterpart, only for the same sense and number"
)
_VEHICLE = Variant("vehicle", "motion on foot → by vehicle, only an established pair")
_PERFECTIVE = Variant(
    "perfective",
    "common imperfective → perfective pair, no added meaning or rare iteratives",
)
_LT_COMPLETION = Variant(
    "perfective",
    "only completion of the same action (valgyti / suvalgyti), skip changes of meaning",
    "Quote both infinitives and contrast them in context only if the prefix adds completion without changing meaning.",
)

# POS not listed here use the standard dictionary card. Form groups are optional but atomic.
_LT = {
    "noun": WordRule(
        ("genitive_singular", "nominative_plural"),
        "genitive singular, nominative plural. Singular-only: genitive singular, vns.; "
        "plural-only: genitive plural, dgs. Keep plural-only headwords plural",
        (_FEMININE,),
        convention="Use nominative singular unless plural-only.",
        number_forms={
            "dgs.": ("genitive_plural", "number"),
            "vns.": ("genitive_singular", "number"),
        },
        genders=("masculine", "feminine", "common"),
        single_words=True,
    ),
    "verb": WordRule(
        ("present_3", "past_3"),
        "3rd person present, 3rd person simple past (not habitual), preserve reflexivity",
        (_VEHICLE, _LT_COMPLETION),
        convention="Use the infinitive. Prefer vehicle over perfective when both apply.",
        single_words=True,
    ),
    "adjective": WordRule(
        ("feminine",),
        "feminine nominative singular, if distinct",
        convention="Use masculine nominative singular unless the sense requires otherwise.",
        single_words=True,
    ),
    "pronoun": WordRule(
        ("genitive", "accusative"),
        "genitive, accusative of this pronoun in the same gender and number if declinable",
        (_FORMAL,),
        single_words=True,
    ),
    "determiner": WordRule(variants=(_FORMAL,)),
    "interjection": WordRule(variants=(_FORMAL,)),
}

# Keep the front short. Give predictable forms only where learners need the
# pattern, and never force a plural, comparison or a counterpart for every sense.
_PLURAL = ("plural",)
_COUNT = "usual plural for this countable sense only"
_IRREGULAR = "irregular plural only, if countable in this sense"
_COMPARISON = WordRule(
    ("comparative", "superlative"), "irregular comparative, superlative only"
)
_OBJECT = WordRule(("object",), "distinct object form of a personal subject pronoun")
_FEM_ADJ = WordRule(("feminine",), "feminine singular only if distinct")
_MF = ("masculine", "feminine")
_MFN = (*_MF, "neuter")
_CASES = ("genitive_singular", "nominative_plural")
_CASE_FORMS = "genitive singular, nominative plural if both exist"
_ASPECT = (_PERFECTIVE, _VEHICLE)


def _romance(verb: WordRule) -> dict[str, WordRule]:
    return {
        "noun": WordRule(_PLURAL, _IRREGULAR, (_FEMININE,), genders=_MF),
        "verb": verb,
        "adjective": _FEM_ADJ,
    }


def _slavic(present: str) -> dict[str, WordRule]:
    return {
        "noun": WordRule(
            _CASES, _CASE_FORMS, (_FEMININE,), convention="Use nominative noun forms."
        ),
        "verb": WordRule(
            ("nonpast_1sg",),
            present,
            _ASPECT,
            convention="Preserve aspect and reflexivity. Prefer a motion pair where applicable.",
        ),
        "adjective": WordRule(
            ("feminine", "neuter"), "feminine, neuter nominative singular if distinct"
        ),
    }


_RULES = {
    "lt": _LT,
    "en": {
        "noun": WordRule(_PLURAL, _IRREGULAR),
        "verb": WordRule(
            ("past", "past_participle"),
            "simple past, past participle for irregular verbs only. Omit for modals",
            convention="Use the bare infinitive, retaining phrasal particles.",
        ),
        "adjective": _COMPARISON,
        "pronoun": _OBJECT,
    },
    "af": {
        "noun": WordRule(_PLURAL, _COUNT),
        "verb": WordRule(
            ("past_participle",), "past participle without het if nontrivial"
        ),
        "adjective": WordRule(("attributive",), "attributive form only if distinct"),
        "pronoun": _OBJECT,
    },
    "de": {
        "noun": WordRule(
            _PLURAL,
            _COUNT + ", no article",
            (_FEMININE,),
            "Capitalize nouns.",
            genders=_MFN,
        ),
        "verb": WordRule(
            ("present_3sg", "preterite_3sg", "past_participle"),
            "3rd singular present, 3rd singular preterite, past participle without auxiliary",
            (_VEHICLE,),
            "Keep separable prefixes attached in infinitives.",
        ),
        "adjective": _COMPARISON,
        "pronoun": WordRule(
            ("accusative", "dative"), "personal pronoun accusative, dative", (_FORMAL,)
        ),
    },
    "nl": {
        "noun": WordRule(_PLURAL, _COUNT + ", no article", (_FEMININE,)),
        "verb": WordRule(
            ("past_singular", "past_participle"),
            "singular past, past participle without auxiliary",
            convention="Use infinitives with separable prefixes attached.",
        ),
        "adjective": _COMPARISON,
        "pronoun": WordRule(_OBJECT.fields, _OBJECT.forms, (_FORMAL,)),
    },
    "is": {
        "noun": WordRule(_CASES, _CASE_FORMS + ", indefinite", genders=_MFN),
        "adjective": WordRule(
            ("feminine", "neuter"), "strong feminine, neuter nominative singular"
        ),
    },
    "fr": _romance(
        WordRule(
            ("present_1sg", "past_participle"),
            "1st singular present, masculine singular past participle, no subject or auxiliary",
            convention="Keep required reflexives (se souvenir) and elision.",
        )
    ),
    "es": _romance(
        WordRule(
            ("present_1sg", "preterite_1sg", "past_participle"),
            "1st singular present, 1st singular preterite, past participle for irregular verbs only",
            convention="Keep pronominal endings and written accents.",
        )
    ),
    "pt": _romance(
        WordRule(
            ("present_1sg", "preterite_1sg", "past_participle"),
            "1st singular present, 1st singular simple preterite, past participle for irregular verbs only",
        )
    ),
    "it": _romance(
        WordRule(
            ("present_1sg", "past_participle"),
            "1st singular present, masculine singular past participle for irregular verbs only",
        )
    ),
    "ru": _slavic("1st singular present (simple future if perfective) without subject"),
    "pl": _slavic("1st singular present (simple future if perfective) without subject"),
    "uk": _slavic("1st singular present (simple future if perfective) without subject"),
    "hr": _slavic("1st singular present without subject"),
    "bs": _slavic("1st singular present without subject"),
    "sr": _slavic("1st singular present without subject"),
    "sk": _slavic(
        "1st singular present (future meaning if perfective) without subject"
    ),
    "cs": _slavic(
        "1st singular present (future meaning if perfective) without subject"
    ),
    "am": {"noun": WordRule(_PLURAL, _IRREGULAR)},
    "sq": {
        "noun": WordRule(
            ("definite_singular", "indefinite_plural"),
            "definite singular, indefinite plural for countable nouns",
            convention="Use indefinite nominative singular unless plural-only.",
        ),
    },
    "hy": {"noun": WordRule(_PLURAL, _COUNT)},
    "xh": {"noun": WordRule(_PLURAL, _COUNT + ", include the full noun prefix")},
    "no": {
        "noun": WordRule(_PLURAL, _COUNT + ", indefinite"),
        "verb": WordRule(
            ("preterite", "past_participle"),
            "preterite, past participle without auxiliary",
        ),
    },
    "tl": {
        "verb": WordRule(
            ("completed", "incomplete", "contemplated"),
            "completed, incomplete, contemplated forms, keeping the same voice",
        ),
    },
    "ae": {"noun": WordRule(_PLURAL, _COUNT + " in Gulf speech", genders=_MF)},
    "hi": {
        "noun": WordRule(
            ("direct_plural",), "direct plural if distinct", (_FEMININE,), genders=_MF
        ),
        "adjective": _FEM_ADJ,
    },
    "tr": {
        "noun": WordRule(
            ("accusative",), "singular accusative only if the stem changes"
        ),
        "verb": WordRule(("aorist_3sg",), "positive 3rd singular aorist"),
    },
    "ar": {
        "noun": WordRule(_PLURAL, _COUNT + ", indefinite", (_FEMININE,), genders=_MF),
        "verb": WordRule(
            ("imperfect_3ms",),
            "3rd masculine singular imperfect indicative",
            convention="Use third-person masculine singular perfect.",
        ),
        "adjective": _FEM_ADJ,
    },
    "pd": {
        "noun": WordRule(_PLURAL, _COUNT + " in Palestinian speech", genders=_MF),
        "verb": WordRule(
            ("present_3ms",),
            "Palestinian habitual present, 3rd masculine singular",
            convention="Use spoken Palestinian 3rd masculine singular past, never substitute MSA.",
        ),
        "adjective": _FEM_ADJ,
    },
    "jp": {
        "verb": WordRule(
            ("class",),
            "verb class",
            convention="Use plain dictionary forms and customary kanji/kana.",
            choices=("五段", "一段", "不規則"),
        ),
        "adjective": WordRule(("class",), "adjective class", choices=("い", "な")),
    },
    "ko": {
        pos: WordRule(
            ("polite_present",),
            "everyday polite present in 요, no subject",
            convention="Use dictionary forms in 다.",
        )
        for pos in ("verb", "adjective")
    },
    "zh": {
        "noun": WordRule(
            ("classifier",),
            "one typical measure word alone for a countable sense",
            convention="Keep classifiers out of the headword.",
            single_words=True,
        ),
        "verb": WordRule(convention="Avoid incidental aspect particles."),
    },
}


def _defaults(codes: str, parts: tuple[str, ...], *variants: Variant) -> None:
    """An explicit language/POS entry always takes precedence over a shared default."""
    for code in codes.split():
        for pos in parts:
            _RULES.setdefault(code, {}).setdefault(pos, WordRule(variants=variants))


_defaults("be bg bs cs hr mk pl sk sl sr uk", ("verb",), _PERFECTIVE, _VEHICLE)
_defaults(
    "ar be bg bs ca cs el es fr he hi hr it lv mk nl pl pt ro sk sl sr uk",
    ("noun",),
    _FEMININE,
)
_defaults(
    "be bg bs cs de es fr hi hr hu it ko lv mk nl pl pt ro ru sk sl sr tr uk",
    ("pronoun", "determiner", "interjection"),
    _FORMAL,
)

_BASE = {"us": "en", "nd": "nl", "xl": "es", "br": "pt"}
_POS = {
    "exclamation": "interjection",
    "number": "numeral",
    "modal verb": "verb",
    "auxiliary verb": "verb",
    "auxiliary": "verb",
    "proper noun": "noun",
}
_DEFAULT = WordRule()


def _language(code: str | None) -> str:
    code = (code or "").lower()
    return _BASE.get(code, code)


def _pos_key(pos: str) -> str:
    pos = pos.strip().lower()
    return _POS.get(pos, pos)


def rule_for(code: str | None, pos: str) -> WordRule:
    return _RULES.get(_language(code), {}).get(_pos_key(pos), _DEFAULT)


def variant_for(code: str, pos: str, kind: str | None) -> Variant | None:
    return next((v for v in rule_for(code, pos).variants if v.kind == kind), None)


def prompt_rules(code: str, word_types: set[str] | None) -> dict[str, WordRule]:
    """English POS hints select the chunk's rules. Validate against actual target POS later."""
    wanted = {_pos_key(pos) for pos in word_types} if word_types is not None else None
    return {
        pos: rule
        for pos, rule in _RULES.get(_language(code), {}).items()
        if wanted is None or pos in wanted
    }


def word_details(code: str | None, pos: str, raw: object) -> dict[str, str] | None:
    """Also accept named fields on revalidation of stored output."""
    rule = rule_for(code, pos)
    fields = rule.fields
    if not fields:
        return None
    if isinstance(raw, dict):
        marker = raw.get("number")
        if isinstance(marker, str) and marker in rule.number_forms:
            fields = rule.number_forms[marker]
        raw = [raw.get(key) for key in fields]
    if not isinstance(raw, list) or len(raw) != len(fields):
        return None
    if any(
        not isinstance(v, str) or not v.isprintable() or not 1 <= len(v.strip()) <= 48
        for v in raw
    ):
        return None
    values = [v.strip() for v in raw]
    if rule.choices and any(v not in rule.choices for v in values):
        return None
    if any(
        not any(char.isalpha() for char in v) or any(c in v for c in "/,;|")
        for v in values
    ):
        return None
    if any(v.casefold() in {"null", "none", "unknown"} for v in values):
        return None
    fields = rule.number_forms.get(values[-1], fields)
    if rule.single_words and any(
        not value.isalpha() for key, value in zip(fields, values) if key != "number"
    ):
        return None
    return dict(zip(fields, values))


@dataclass(frozen=True)
class VariantNote:
    rule: Variant
    text: str


def variant_note(code: str, word: dict) -> VariantNote | None:
    variant = variant_for(code, word.get("pos") or "", word.get("variant_kind"))
    text = word.get("variant_text")
    return VariantNote(variant, text) if variant and variant.note and text else None
