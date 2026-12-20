"""
Service for generating LLM prompts.
"""
from app.models.enums import LemmaGender
from app.services.lemma_service.generation_context import LemmaGenerationContext
from app.services.lemma_service.word_details import VariantNote, WordRule, prompt_rules

# Map language code (as stored in DB) to full language name.
LANGUAGE_CODE_TO_NAME = {
    "af": "Afrikaans",
    "ag": "Ancient Greek (Attic/Koine, polytonic Greek script) — not Modern Greek",
    "am": "Amharic",
    "ar": "Arabic (MSA) — Modern Standard Arabic (فصحى); formal written and broadcast Arabic",
    "eg": "Arabic (Egyptian) — Egyptian Arabic dialect (مصري); everyday spoken Arabic of Egypt",
    "pd": "Arabic (Palestinian) — Palestinian Arabic dialect; Levantine spoken Arabic of Palestine",
    "sh": "Arabic (Levantine) — Levantine Arabic dialect (شامي); spoken Arabic of Lebanon, Syria, and Jordan",
    "ma": "Arabic (Maghrebi) — Maghrebi Arabic dialect (دارجة); spoken Arabic of Morocco, Algeria, Tunisia, and Libya",
    "ae": "Arabic (Gulf) — Gulf Arabic dialect (خليجي); spoken Arabic of the Arabian Gulf states",
    "az": "Azerbaijani",
    "be": "Belarusian",
    "bg": "Bulgarian",
    "bh": "Biblical Hebrew (Classical/Tiberian Hebrew, pointed Hebrew script) — not Modern Hebrew",
    "bn": "Bengali",
    "bo": "Tibetan",
    "bs": "Bosnian",
    "ca": "Catalan",
    "cy": "Welsh",
    "cs": "Czech",
    "cu": "Old Church Slavonic (Old Bulgarian / Church Slavonic, Early Cyrillic) — not Modern Russian, Bulgarian, or Serbian",
    "da": "Danish",
    "dt": "Dothraki (constructed language from Game of Thrones / A Song of Ice and Fire by David J. Peterson, Romanized Latin script)",
    "de": "German",
    "ee": "Estonian",
    "ev": "Sindarin (Elvish from J.R.R. Tolkien's Lord of the Rings, Romanized Latin script)",
    "el": "Greek",
    "eo": "Esperanto",
    "en": "English (British)",
    "us": "English (American)",
    "fa": "Persian",
    "es": "Spanish (Spain)",
    "xl": "Spanish (Latin America)",
    "eu": "Basque",
    "fi": "Finnish",
    "fr": "French",
    "ga": "Irish (Gaelic)",
    "gd": "Scottish Gaelic",
    "gu": "Gujarati",
    "ha": "Hausa",
    "hi": "Hindi",
    "hk": "Cantonese (Yue Chinese, Hong Kong; traditional Chinese characters)",
    "hr": "Croatian",
    "hv": "High Valyrian (constructed language from Game of Thrones / A Song of Ice and Fire by David J. Peterson, Romanized Latin script)",
    "hu": "Hungarian",
    "hy": "Armenian",
    "ig": "Igbo",
    "id": "Indonesian",
    "ia": "Interlingua",
    "is": "Icelandic",
    "it": "Italian",
    "km": "Khmer",
    "kn": "Kannada",
    "kk": "Kazakh",
    "jv": "Javanese",
    "jp": "Japanese",
    "ka": "Georgian",
    "ko": "Korean",
    "ku": "Kurdish",
    "ky": "Kyrgyz",
    "lo": "Lao",
    "lt": "Lithuanian",
    "la": "Latin",
    "lv": "Latvian",
    "mg": "Malagasy",
    "mi": "Māori (te reo Māori; New Zealand)",
    "mk": "Macedonian",
    "ml": "Malayalam",
    "mn": "Mongolian",
    "mr": "Marathi",
    "ms": "Malay",
    "mt": "Maltese",
    "my": "Burmese",
    "ne": "Nepali",
    "nl": "Dutch (Flemish)",
    "nd": "Dutch (Netherlands)",
    "no": "Norwegian",
    "oe": "Old English (Anglo-Saxon, West Saxon; Latin script with þ ð æ ƿ) — not Modern English or Early Modern/Shakespearean English",
    "om": "Oromo",
    "on": "Old Norse (Old West Norse / Old Icelandic; Latin script with þ ð æ ǫ) — not Modern Icelandic or Norwegian",
    "or": "Odia",
    "pa": "Punjabi",
    "pi": "Pali (Pāli; Classical/Theravāda canonical language, Devanagari) — not Hindi or Sanskrit",
    "pl": "Polish",
    "ps": "Pashto",
    "pt": "Portuguese (Portugal)",
    "br": "Portuguese (Brazil)",
    "ro": "Romanian",
    "ru": "Russian",
    "sa": "Sanskrit (संस्कृतम्; Classical Sanskrit, Devanagari) — not Hindi",
    "sd": "Sindhi",
    "he": "Hebrew",
    "sw": "Swahili",
    "si": "Sinhala",
    "sk": "Slovak",
    "sl": "Slovenian",
    "so": "Somali",
    "sq": "Albanian",
    "sr": "Serbian",
    "sv": "Swedish",
    "ta": "Tamil",
    "te": "Telugu",
    "tl": "Filipino",
    "th": "Thai",
    "ti": "Tigrinya",
    "tg": "Tajik",
    "tk": "Turkmen",
    "tr": "Turkish",
    "uk": "Ukrainian",
    "ur": "Urdu",
    "uz": "Uzbek",
    "vi": "Vietnamese",
    "wu": "Wu (Shanghainese)",
    "wy": "Literary Chinese (文言文 / Classical Chinese, traditional characters) — not Modern Mandarin",
    "xh": "Xhosa",
    "yo": "Yoruba",
    "zh": "Mandarin Chinese",
    "zu": "Zulu",
}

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
        instructions.append(f"Use {optional} only for the actual target POS. Omit if uncertain or inapplicable.")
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


_WORD_RULES = f"""- Translate the English headword in its defined sense and register. Use POS, topic and example
  to disambiguate. Ignore incidental details.
- Choose one idiomatic equivalent a native teacher would teach first. Prefer common neutral usage
  in this variety, a single word if equally natural, otherwise an established expression.
  Avoid calques, paraphrases and needless synonym changes. Concepts may share a translation.
- Use the conventional dictionary headword. Preserve spelling, case, diacritics, required reflexives,
  particles and complements. No alternatives, annotations or nonessential leading articles/determiners.
- Report actual target POS even if different: {_LEMMA_POS_ALLOWED}.
- Match IPA and metadata to that choice. Use CEFR only for the definition and example.
  Define this sense starting with a capital letter. Write the example entirely in the target language.
  Adapt the source example only if natural. It MUST contain the translated headword or its natural inflection."""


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
    ipa_instruction = (
        "IPA for how the Elvish word/phrase is pronounced (standard IPA symbols)"
        if code == "ev"
        else "IPA for how the word/phrase is pronounced (standard IPA symbols)"
        if code in ("dt", "hv")
        else "pronunciation in standard IPA symbols"
    )
    script_lines_str, default_script_code = _format_script_json_lines(scripts)
    kind = (entry_kind or "").strip().lower()
    is_word = kind == "word"

    if is_word:
        role = "Edit a bilingual learner's dictionary."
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
        task_rules = f"{_WORD_RULES}\n{extra}".rstrip()
    else:
        role = "Translate English phrases and sentences for language learners."
        json_block = f"""{{
  "scripts": [
{script_lines_str}
  ],
  "ipa": "{ipa_instruction}",
  "description": "in {name}, one or two short learner-facing sentences (about 25 words max total) explaining a grammatical feature of the phrase"
}}"""
        task_rules = (
            "- Translate the complete phrase naturally, preserving meaning, tone, tense and negation.\n"
            "- Keep all grammatically required words, including articles and determiners.\n"
            "- Start the grammar explanation with a capital letter."
        )

    return (
        f"{role}\nReturn ONLY valid JSON matching this shape for {language_spec}:\n{json_block}\n\n"
        f"Rules:\n{task_rules}\n"
        "- Render the same translation once per requested script_code, keeping codes unchanged.\n"
        f'- The default script is "{default_script_code}".'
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
) -> str:
    """
    Stable leading user-prompt prefix for grammar breakdown (identical bytes per language pair).

    Pair with ``build_grammar_breakdown_dynamic_user_suffix`` via ``build_grammar_breakdown_user_prompt``.
    """
    phrase_code = phrase_language_code.lower()
    expl_code = explanation_language_code.lower()
    phrase_lang_name = LANGUAGE_CODE_TO_NAME.get(phrase_code, phrase_code.upper())
    expl_lang_name = LANGUAGE_CODE_TO_NAME.get(expl_code, expl_code.upper())
    kind = (entry_kind or "sentence").strip().lower()

    if kind == "word":
        json_footer = (
            'Return ONLY a JSON object with one key, "notes": a list of 2–4 objects. Keys per object: '
            '"feature" (short label, 1–3 words), "explanation" (one or two brief sentences). '
            "Never return an empty list. No markdown.\n\n"
            '{"notes": [{"feature": "...", "explanation": "..."}, ...]}'
        )
        return f"""You write notes about one word for a learner. The headword is in {phrase_lang_name}; the learner reads every note in {expl_lang_name} only.

Analyse the headword in the section below the delimiter. When its meaning is given, write about the word in that meaning (other meanings only as a note on look-alikes).

Give 2–4 notes, the most interesting first: what a curious learner would be glad to know and would not guess. Choose from, for example:
- typical usage: the collocations, set phrases or idioms it lives in; the situations or register where natives use it (or avoid it)
- etymology: where it comes from, when the story helps to remember it or links it to words the learner may know
- homonyms and look-alikes: other meanings of the same form, words easily confused with it, false friends with {expl_lang_name}
- a striking cultural or regional note (e.g. it is used differently in one country)
- grammar that trips learners up: an irregular plural, gender exceptions, separable or irregular verb forms, a case it governs

Plain grammar facts (plural, diminutive, gender, article) only when they are irregular or surprising, or when nothing else is worth noting. Be concrete: quote the collocation, the other meaning, the source word. Never invent: leave out an etymology or meaning you are not sure of. Skip what the translation already says.

Rules:
- BOTH "feature" and "explanation" are written entirely in {expl_lang_name}. Do not draft them in {phrase_lang_name}; you may quote the headword, a collocation or a word form in {phrase_lang_name} inside "explanation".

{json_footer}"""

    json_footer = (
        f'Return ONLY a JSON object with one key, "groups": a list of objects with "word_group" '
        f'(chunk in {phrase_lang_name}) and "explanation" (one brief sentence in {expl_lang_name}). '
        "Never return an empty list. No markdown.\n\n"
        '{"groups": [{"word_group": "...", "explanation": "..."}, ...]}'
    )
    task_rules = f"""Analyse the sentence in the section below the delimiter.

Split by clause if there is more than one; inside each clause, group words that belong together. Each "word_group" is in {phrase_lang_name}. One short grammar note per group in {expl_lang_name}—keep explanations brief."""

    swap_guard = (
        f"Critical: do not swap JSON columns—\"word_group\" must be only {phrase_lang_name} "
        f"(fragments from the text); each \"explanation\" must be a full grammar note in "
        f"{expl_lang_name} only (the learner's language for notes), not in {phrase_lang_name}."
    )
    return f"""You write grammar notes for a learner. The text is in {phrase_lang_name}; the learner reads every note in {expl_lang_name} only.

{task_rules}

{swap_guard}

{json_footer}"""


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
    if note and entry_kind == "word":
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
    )
    key = "notes" if (entry_kind or "").strip().lower() == "word" else "groups"
    if key == "notes":
        for rule in dict.fromkeys(note.rule for _, _, _, note in items if note):
            static_prefix += f"\nIf {rule.kind} supplied: {rule.note}"
    head = (
        f"{static_prefix}\n\n"
        f"BATCH: below the delimiter are {len(items)} separate items, each after a line "
        "'### item <id>'. Apply every rule above to each item on its own. Return ONE JSON object "
        f'{{"items": [{{"id": <id>, "{key}": [...as described above...]}}, ...]}} '
        "with exactly one entry per item, in the same order."
    )
    body = "\n\n".join(
        f"### item {item_id}\n"
        + build_grammar_breakdown_dynamic_user_suffix(
            text, entry_kind=entry_kind, phrase_language_code=phrase_language_code, meaning=meaning, note=note
        )
        for item_id, text, meaning, note in items
    )
    return f"{head}{_GRAMMAR_BREAKDOWN_SOURCE_DELIM}{body}"


def generate_ipa_from_phrase_prompt(phrase: str, target_language: str) -> str:
    """Generate prompt for IPA-only output from a phrase in target language."""
    code = target_language.lower()
    name = LANGUAGE_CODE_TO_NAME.get(code, code.upper())
    language_spec = f"{name} (language code: {code})"
    ipa_instruction = (
        "Use the pronunciation standard used for Sindarin (Elvish) written in Romanized Latin script."
        if code == "ev"
        else "Use the pronunciation standard used for this constructed language written in Romanized Latin script (David J. Peterson / Game of Thrones)."
        if code in ("dt", "hv")
        else "Use standard IPA symbols."
    )
    return f"""You are a language learning assistant.

Task:
- The phrase is already in {language_spec}.
- Generate ONLY its IPA pronunciation.
- {ipa_instruction}
- Return IPA symbols only (no surrounding slashes `/.../` and no square brackets `[...]`).

Phrase:
"{phrase}"

Return ONLY valid JSON (no markdown, no explanations):
{{
  "ipa": "IPA pronunciation for the phrase"
}}"""


def generate_description_from_phrase_prompt(phrase: str, target_language: str) -> str:
    """Generate prompt for description-only output from a phrase in target language."""
    code = target_language.lower()
    name = LANGUAGE_CODE_TO_NAME.get(code, code.upper())
    language_spec = f"{name} (language code: {code})"
    return f"""You are a language learning assistant.

Task:
- The phrase is already in {language_spec}.
- Write a short learner-facing grammatical description in {name}.
- Write one or two full, clear sentences (about 25 words max total).
- Do not translate the phrase and do not explain lexical meaning only.
- Focus on grammar (e.g. case, aspect, word order, particles, agreement).
- Start the description with a capital letter.

Phrase:
"{phrase}"

Return ONLY valid JSON (no markdown, no explanations):
{{
  "description": "In {name}, one or two short sentences explaining a grammatical feature of the phrase"
}}"""
