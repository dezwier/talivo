"""
Service for generating LLM prompts.
"""
from app.llm_config import LANGUAGE_CODE_TO_NAME, load_config
from app.models.enums import LemmaGender
from app.script_config import romanization_standard
from app.services.lemma_service.generation_context import LemmaGenerationContext
from app.services.lemma_service.word_details import VariantNote, WordRule, prompt_rules

_LEMMAS = load_config("lemmas")
_BREAKDOWNS = load_config("breakdowns")
_REPAIRS = load_config("lemma_repairs")

# Dynamic source material is appended after this delimiter (static prefix first for implicit caching).
_LEMMA_SOURCE_DELIM = "\n\n---\n\nSource to translate:\n\n"

_LEMMA_POS_ALLOWED = (
    "noun, proper noun, pronoun, verb, adjective, adverb, adposition, determiner, "
    "article, numeral, conjunction, particle, interjection, auxiliary, modal verb, "
    "classifier, other"
)


def _format_script_json_lines(scripts: list[dict[str, object]]) -> tuple[str, str]:
    script_lines = []
    default_script_code = ""
    sorted_scripts = sorted(
        scripts,
        key=lambda s: str(s.get("script_code", "")).strip().lower(),
    )
    for script in sorted_scripts:
        script_code = str(script.get("script_code", "")).strip()
        script_name = str(script.get("script_name", "")).strip()
        if script.get("is_default", False):
            default_script_code = script_code
        script_lines.append(
            f'    {{"script_code": "{script_code}", "text": "translation in {script_name}"}}'
        )
    return ",\n".join(script_lines), default_script_code


def _word_instructions(
    name: str, rules: dict[str, WordRule], *, has_gender: bool, has_multiple_articles: bool,
) -> tuple[str, str]:
    lines = ['    "pos": "lowercase English POS"']
    if has_gender:
        genders = rules.get("noun", WordRule()).genders or tuple(g.value for g in LemmaGender)
        lines.append(f'    "gender": "noun only: {" | ".join(genders)} | null"')
    if has_multiple_articles:
        lines.append('    "article": "noun only: lowercase definite article or null"')
    lines.append(f'    "example_sentence": "short {name} example that contains the translated headword"')
    instructions = []
    has_details = any(rule.fields for rule in rules.values())
    if has_details:
        lines.append('    "details": ["forms or labels in target language and default script, in order below"]')
    variants = {v.kind: v for rule in rules.values() for v in rule.variants}
    if variants:
        kinds = " | ".join(variants)
        lines.append(f'    "variant": {{"kind": "{kinds}", "text": "second dictionary form"}}')
    if variants or has_details:
        optional = " and ".join(k for k, enabled in (("details", has_details), ("variant", variants)) if enabled)
        instructions.append(_LEMMAS["optional"].format(fields=optional))
    for pos, rule in rules.items():
        parts = [rule.convention] if rule.convention else []
        if rule.forms:
            choices = f" ({' | '.join(rule.choices)})" if rule.choices else ""
            parts.append(f"details array: {rule.forms}{choices}.")
        if rule.variants:
            parts.append("variant: " + " or ".join(v.kind for v in rule.variants) + ".")
        instructions.append(f"- {pos}: " + " ".join(parts))
    instructions.extend(f"- {v.kind}: {v.instruction}." for v in variants.values())
    return ",\n".join(lines), "\n".join(instructions)


def lemma_batch_instructions(count: int) -> str:
    return _LEMMAS["batch"].replace("{count}", str(count))


def build_lemma_static_user_prefix(
    *,
    target_language: str,
    scripts: list[dict[str, object]],
    entry_kind: str,
    word_types: set[str] | None = None,
    has_gender: bool = False,
    has_multiple_articles: bool = False,
) -> str:
    """
    Stable prefix for one language, kind and set of source POS hints.

    Must stay at the start of the user message; pair with ``build_lemma_dynamic_user_suffix``
    via ``build_lemma_user_prompt`` so variable fields sit after ``_LEMMA_SOURCE_DELIM``.
    """
    code = target_language.lower()
    name = LANGUAGE_CODE_TO_NAME.get(code, code.upper())
    language_spec = f"{name} (language code: {code})"
    ipa_instruction = "pronunciation in standard IPA symbols"
    if code in ("ev", "dt", "hv"):
        ipa_instruction = _REPAIRS["ev" if code == "ev" else "dt_hv"]
    script_lines_str, default_script_code = _format_script_json_lines(scripts)
    kind = (entry_kind or "").strip().lower()
    is_word = kind == "word"

    if is_word:
        role = _LEMMAS["word_role"]
        nouns = word_types is None or any(pos.lower() in ("noun", "proper noun") for pos in word_types)
        lemma_word_lines_str, extra = _word_instructions(
            name, prompt_rules(code, word_types),
            has_gender=has_gender and nouns,
            has_multiple_articles=has_multiple_articles and nouns,
        )
        json_block = f"""{{
  "scripts": [
{script_lines_str}
  ],
  "ipa": "{ipa_instruction}",
  "description": "learner-friendly dictionary definition in {name}",
  "lemma_word": {{
{lemma_word_lines_str}
  }}
}}"""
        rules = _LEMMAS["word_rules"].format(pos=_LEMMA_POS_ALLOWED)
        task_rules = f"{rules}\n{extra}".rstrip()
    else:
        role = _LEMMAS["sentence_role"]
        json_block = f"""{{
  "scripts": [
{script_lines_str}
  ],
  "ipa": "{ipa_instruction}",
  "description": "in {name}, one or two short sentences (about 25 words max total) explaining a grammatical feature of the phrase"
}}"""
        task_rules = _LEMMAS["sentence_rules"]

    shared = _LEMMAS["shared"].format(script=default_script_code)
    # A language written in another script has one way to be written in Latin letters.
    standard = romanization_standard(code)
    if standard:
        shared = f"{shared}\n{_LEMMAS['romanization'].format(standard=standard).strip()}"
    return (
        f"{role}\nUse only JSON. Card shape for {language_spec}:\n{json_block}\n\n"
        f"Rules:\n{task_rules}\n{shared}"
    )


def build_lemma_dynamic_user_suffix(
    context: LemmaGenerationContext,
    target_language: str,
) -> str:
    """Trailing user-prompt suffix: concept-specific fields, most variable last."""
    code = target_language.lower()
    name = LANGUAGE_CODE_TO_NAME.get(code, code.upper())
    language_spec = f"{name} (language code: {code})"

    parts: list[str] = []
    if context.topic_description and context.topic_description.strip():
        parts.append(f"Topic context (disambiguation/style only): {context.topic_description.strip()}")
    if context.attribution and context.attribution.strip() and not context.is_word:
        parts.append(f"Attribution: {context.attribution.strip()}")

    if context.is_word:
        if context.word_type:
            parts.append(f"Part of speech: {context.word_type}")
        if context.cefr:
            parts.append(f"CEFR level: {context.cefr}")
        if context.description:
            parts.append(f"Definition (English): {context.description}")
        if context.example_sentence:
            parts.append(f"Example sentence (English): {context.example_sentence}")
        parts.append(f"Headword: {context.term}")
    else:
        if context.description:
            parts.append(f"Context (English, for disambiguation only): {context.description}")
        elif not context.attribution:
            parts.append("Infer one clear meaning for the phrase.")
        parts.append(f"Phrase: {context.term}")
        parts.append(f"Translate this phrase to {language_spec}.")

    return "\n\n".join(parts)


def build_lemma_user_prompt(
    context: LemmaGenerationContext,
    target_language: str,
    *,
    scripts: list[dict[str, object]],
    has_gender: bool = False,
    has_multiple_articles: bool = False,
) -> str:
    """Full user prompt: static JSON/rules prefix, then delimiter, then dynamic source."""
    static_prefix = build_lemma_static_user_prefix(
        target_language=target_language,
        scripts=scripts,
        entry_kind=context.entry_kind,
        word_types={context.word_type} if context.word_type else set(),
        has_gender=has_gender,
        has_multiple_articles=has_multiple_articles,
    )
    dynamic_suffix = build_lemma_dynamic_user_suffix(context, target_language)
    return f"{static_prefix}{_LEMMA_SOURCE_DELIM}{dynamic_suffix}"


_GRAMMAR_BREAKDOWN_SOURCE_DELIM = "\n\n---\n\nText to analyse:\n\n"


def build_grammar_breakdown_static_user_prefix(
    *,
    entry_kind: str,
    phrase_language_code: str,
    explanation_language_code: str,
    batch_size: int | None = None,
) -> str:
    """
    Stable breakdown rules for one pair, entry kind and response format.

    Pair with ``build_grammar_breakdown_dynamic_user_suffix`` via ``build_grammar_breakdown_user_prompt``.
    """
    phrase_code = phrase_language_code.lower()
    expl_code = explanation_language_code.lower()
    phrase_lang_name = LANGUAGE_CODE_TO_NAME.get(phrase_code, phrase_code.upper())
    expl_lang_name = LANGUAGE_CODE_TO_NAME.get(expl_code, expl_code.upper())
    kind = (entry_kind or "sentence").strip().lower()

    word = kind == "word"
    rules = _BREAKDOWNS["word" if word else "sentence"]
    rules = rules.replace("{source}", phrase_lang_name).replace("{reader}", expl_lang_name)
    key = "notes" if word else "groups"
    if batch_size is None:
        envelope = _BREAKDOWNS["single"]
    else:
        envelope = _BREAKDOWNS["batch"].replace("{count}", str(batch_size))
    return rules + "\n" + envelope.replace("{key}", key)


def build_grammar_breakdown_dynamic_user_suffix(
    phrase: str,
    *,
    entry_kind: str,
    phrase_language_code: str,
    meaning: str | None = None,
    note: VariantNote | None = None,
) -> str:
    """Trailing suffix: the surface form, and for a word the card's English meaning."""
    phrase_code = phrase_language_code.lower()
    phrase_lang_name = LANGUAGE_CODE_TO_NAME.get(phrase_code, phrase_code.upper())
    kind = (entry_kind or "sentence").strip().lower()
    text = phrase.strip()
    if kind == "word":
        line = f"Headword ({phrase_lang_name}): \"{text}\""
        if meaning and meaning.strip():
            line += f"\nMeaning (English): {meaning.strip()}"
        if note:
            line += f"\n{note.rule.kind}: {note.text}"
        return line
    return f"Sentence ({phrase_lang_name}): \"{text}\""


def build_grammar_breakdown_user_prompt(
    phrase: str,
    phrase_language_code: str,
    explanation_language_code: str,
    entry_kind: str,
    meaning: str | None = None,
    note: VariantNote | None = None,
) -> str:
    """Full user prompt: static rules first, delimiter, then headword or sentence text."""
    static_prefix = build_grammar_breakdown_static_user_prefix(
        entry_kind=entry_kind,
        phrase_language_code=phrase_language_code,
        explanation_language_code=explanation_language_code,
    )
    if note and (entry_kind or "").strip().lower() == "word":
        static_prefix += f"\nIf {note.rule.kind} supplied: {note.rule.note}"
    dynamic_suffix = build_grammar_breakdown_dynamic_user_suffix(
        phrase,
        entry_kind=entry_kind,
        phrase_language_code=phrase_language_code,
        meaning=meaning,
        note=note,
    )
    return f"{static_prefix}{_GRAMMAR_BREAKDOWN_SOURCE_DELIM}{dynamic_suffix}"


def build_grammar_breakdown_batch_prompt(
    items: list[tuple[int, str, str | None, VariantNote | None]],
    *,
    entry_kind: str,
    phrase_language_code: str,
    explanation_language_code: str,
) -> str:
    """The static rules once, then every ``(id, text, meaning, note)`` under ``### item <id>``."""
    static_prefix = build_grammar_breakdown_static_user_prefix(
        entry_kind=entry_kind,
        phrase_language_code=phrase_language_code,
        explanation_language_code=explanation_language_code,
        batch_size=len(items),
    )
    if (entry_kind or "").strip().lower() == "word":
        for rule in dict.fromkeys(note.rule for _, _, _, note in items if note):
            static_prefix += f"\nIf {rule.kind} supplied: {rule.note}"
    body = "\n\n".join(
        f"### item {item_id}\n"
        + build_grammar_breakdown_dynamic_user_suffix(
            text, entry_kind=entry_kind, phrase_language_code=phrase_language_code, meaning=meaning, note=note
        )
        for item_id, text, meaning, note in items
    )
    return f"{static_prefix}{_GRAMMAR_BREAKDOWN_SOURCE_DELIM}{body}"


def generate_ipa_from_phrase_prompt(phrase: str, target_language: str) -> str:
    """Generate prompt for IPA-only output from a phrase in target language."""
    code = target_language.lower()
    name = LANGUAGE_CODE_TO_NAME.get(code, code.upper())
    language_spec = f"{name} (language code: {code})"
    standard = {"ev": "ev", "dt": "dt_hv", "hv": "dt_hv"}.get(code, "standard")
    return _REPAIRS["ipa"].format(
        language_spec=language_spec, ipa_instruction=_REPAIRS[standard], phrase=phrase
    )


def generate_description_from_phrase_prompt(phrase: str, target_language: str) -> str:
    """Generate prompt for description-only output from a phrase in target language."""
    code = target_language.lower()
    name = LANGUAGE_CODE_TO_NAME.get(code, code.upper())
    language_spec = f"{name} (language code: {code})"
    return _REPAIRS["description"].format(language_spec=language_spec, name=name, phrase=phrase)
