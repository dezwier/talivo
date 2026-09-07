"""
Service for generating LLM prompts.
"""
from app.services.lemma_service.generation_context import LemmaGenerationContext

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

WORD_TYPE_TO_POS_HINT = {
    "noun": "noun",
    "verb": "verb",
    "adjective": "adjective",
    "adverb": "adverb",
    "preposition": "preposition",
    "conjunction": "conjunction",
    "determiner": "determiner",
    "pronoun": "pronoun",
    "exclamation": "interjection",
    "number": "numeral",
    "modal verb": "modal verb",
    "auxiliary verb": "auxiliary",
    "infinitive marker": "particle",
}

_LEMMA_JSON_RULES_HEADER = """You are a language learning assistant.
Return ONLY valid JSON (no markdown, no explanations)."""

# Dynamic source material is appended after this delimiter (static prefix first for implicit caching).
_LEMMA_SOURCE_DELIM = "\n\n---\n\nSource to translate:\n\n"

_LEMMA_POS_ALLOWED = (
    "noun, proper noun, pronoun, verb, adjective, adverb, adposition, determiner, "
    "article, numeral, conjunction, particle, interjection, auxiliary, modal verb, "
    "classifier, other"
)


def _pos_hint(context: LemmaGenerationContext) -> str:
    if not context.word_type:
        return ""
    return WORD_TYPE_TO_POS_HINT.get(context.word_type.lower(), context.word_type)


def _build_source_context(context: LemmaGenerationContext) -> str:
    if context.is_word:
        lines = [f"Headword: {context.term}"]
        if context.word_type:
            lines.append(f"Part of speech: {context.word_type}")
        if context.cefr:
            lines.append(f"CEFR level: {context.cefr}")
        if context.description:
            lines.append(f"Definition (English): {context.description}")
        if context.example_sentence:
            lines.append(f"Example sentence (English): {context.example_sentence}")
        return "\n".join(lines)

    lines = [f"Phrase: {context.term}"]
    if context.description:
        lines.append(f"Context (English, for disambiguation only): {context.description}")
    elif context.attribution:
        lines.append(f"Context (for disambiguation only): {context.attribution}")
    else:
        lines.append("Infer one clear meaning for the phrase.")
    return "\n".join(lines)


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


def _lemma_word_json_lines(
    language_name: str,
    *,
    has_gender: bool,
    has_multiple_articles: bool,
) -> str:
    lines = ['    "pos": "canonical part-of-speech name in English, lowercase"']
    if has_gender:
        lines.append(
            '    "gender": "masculine | feminine | neuter | common | uter | animate | inanimate | personal | impersonal | virile | nonvirile | human | nonhuman | other | null"'
        )
    if has_multiple_articles:
        lines.append('    "article": "canonical definite article in lowercase, or null"')
    lines.append(
        f'    "example_sentence": "short usage sentence in {language_name} that contains the translated headword"'
    )
    return ",\n".join(lines)


def _capability_rules(*, has_gender: bool, has_multiple_articles: bool) -> str:
    rules = []
    if has_gender:
        rules.append("- For lemma_word.gender, use only the listed allowed values or null.")
    if has_multiple_articles:
        rules.append("- Keep lemma_word.article lowercase and definite; use null where not applicable.")
    return "\n".join(rules)


def build_lemma_static_user_prefix(
    *,
    target_language: str,
    scripts: list[dict[str, object]],
    entry_kind: str,
    has_gender: bool = False,
    has_multiple_articles: bool = False,
) -> str:
    """
    Stable leading user-prompt prefix (identical bytes across concepts).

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
    capability_rules_str = _capability_rules(
        has_gender=has_gender,
        has_multiple_articles=has_multiple_articles,
    )
    kind = (entry_kind or "").strip().lower()
    is_word = kind == "word"

    if is_word:
        lemma_word_lines_str = _lemma_word_json_lines(
            name,
            has_gender=has_gender,
            has_multiple_articles=has_multiple_articles,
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
        task_rules = (
            "- Translate the English dictionary headword in the source section below the delimiter.\n"
            "- Return headword script texts, IPA, a learner definition, and lemma_word metadata.\n"
            "- description must define the translated headword for learners and start with a capital letter.\n"
            "- lemma_word.example_sentence must be written entirely in the target language and MUST "
            "contain the translated headword (the default scripts[].text, or a natural inflected/"
            "conjugated form of that same word). Do not write an example that only describes the "
            "meaning, uses a synonym, or keeps the English word.\n"
            "- Keep lemma_word.pos in English lowercase. Preferred values: "
            f"{_LEMMA_POS_ALLOWED}."
        )
    else:
        json_block = f"""{{
  "scripts": [
{script_lines_str}
  ],
  "ipa": "{ipa_instruction}",
  "description": "in {name}, one or two short learner-facing sentences (about 25 words max total) explaining a grammatical feature of the phrase"
}}"""
        task_rules = (
            "- Translate the English phrase in the source section below the delimiter.\n"
            "- Return script texts, IPA, and a grammar-focused description. Do not return lemma_word.\n"
            "- description must stay grammar-focused (do not define lexical meaning only) and start with a capital letter."
        )

    shared_rules = f"""- Target language: {language_spec}.
- Return one row for each requested script_code; keep script_code values exactly as requested.
- The default script is "{default_script_code}".
- Keep each scripts[].text as the bare headword only (no leading articles/determiners).
{capability_rules_str}"""

    return (
        f"{_LEMMA_JSON_RULES_HEADER}\n\n"
        f"JSON shape for {language_spec}:\n{json_block}\n\n"
        f"Rules:\n{task_rules}\n{shared_rules}"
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
        parts.append(f"Translate this headword to {language_spec}.")
        pos_hint = _pos_hint(context)
        if pos_hint:
            parts.append(
                f"Set lemma_word.pos to `{pos_hint}` unless the target language requires "
                "a more specific English POS label from the allowed list."
            )
        if context.example_sentence:
            parts.append(
                "Adapt lemma_word.example_sentence from the English example when possible, "
                "but write it entirely in the target language."
            )
        parts.append(
            f"lemma_word.example_sentence MUST contain the {name} translation of "
            f'"{context.term}" (or a natural inflected/conjugated form of that translation). '
            "Do not omit the word."
        )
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
        has_gender=has_gender,
        has_multiple_articles=has_multiple_articles,
    )
    dynamic_suffix = build_lemma_dynamic_user_suffix(context, target_language)
    return f"{static_prefix}{_LEMMA_SOURCE_DELIM}{dynamic_suffix}"


def build_lemma_cached_system_instruction(
    *,
    target_language: str,
    scripts: list[dict[str, object]],
    entry_kind: str,
    has_gender: bool = False,
    has_multiple_articles: bool = False,
) -> str:
    """Deprecated alias: use ``build_lemma_static_user_prefix`` (same bytes)."""
    return build_lemma_static_user_prefix(
        target_language=target_language,
        scripts=scripts,
        entry_kind=entry_kind,
        has_gender=has_gender,
        has_multiple_articles=has_multiple_articles,
    )


def generate_lemma_user_prompt(
    context: LemmaGenerationContext,
    target_language: str,
    *,
    scripts: list[dict[str, object]] | None = None,
    has_gender: bool = False,
    has_multiple_articles: bool = False,
) -> str:
    """Build user prompt with static prefix first; requires ``scripts`` when used."""
    if scripts is None:
        raise ValueError("scripts is required for generate_lemma_user_prompt")
    return build_lemma_user_prompt(
        context,
        target_language,
        scripts=scripts,
        has_gender=has_gender,
        has_multiple_articles=has_multiple_articles,
    )


def generate_lemma_system_instruction(context: LemmaGenerationContext) -> str:
    """Deprecated: source context now lives in the user prompt. Kept for tests/callers."""
    parts = [_build_source_context(context)]
    if context.topic_description and context.topic_description.strip():
        parts.append(f"Topic context (disambiguation/style only): {context.topic_description.strip()}")
    if context.attribution and context.attribution.strip() and not context.is_word:
        parts.append(f"Attribution: {context.attribution.strip()}")
    if context.is_word:
        parts.append(
            "Translate this dictionary word. Return headword script texts, IPA, "
            "a learner definition, and lemma_word metadata."
        )
    else:
        parts.append(
            "Translate this sentence or phrase. Return script texts, IPA, and a "
            "grammar-focused description. Do not return lemma_word."
        )
    return "\n\n".join(parts)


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
    kind = (entry_kind or "phrase").strip().lower()

    if kind == "word":
        json_footer = (
            'Return ONLY valid JSON: an array of 1–3 objects. Keys per object: "feature" '
            '(short label), "explanation" (one brief sentence). No markdown.\n\n'
            '[{"feature": "...", "explanation": "..."}, ...]'
        )
        return f"""You write grammar notes for a learner. The headword is in {phrase_lang_name}; the learner reads every note in {expl_lang_name} only.

Analyse the headword in the section below the delimiter.

Up to 3 bullets. BOTH "feature" and "explanation" must be written entirely in {expl_lang_name} (same language for the short title and the sentence). Describe grammar of this {phrase_lang_name} word (e.g. plural/inflection, verb pattern, gender/class, register, false friends, collocation, morphology)—omit the rest.

Rules:
- Do not draft "feature" or "explanation" in {phrase_lang_name}; both fields are learner-facing text in {expl_lang_name} only. You may quote the headword or a tiny morphological fragment inside "explanation" when necessary.

{json_footer}"""

    json_footer = (
        f'Return ONLY valid JSON: an array of objects with "word_group" (chunk in {phrase_lang_name}) '
        f'and "explanation" (one brief sentence in {expl_lang_name}). No markdown.\n\n'
        '[{"word_group": "...", "explanation": "..."}, ...]'
    )
    if kind == "sentence":
        task_rules = f"""Analyse the sentence in the section below the delimiter.

Split by clause if there is more than one; inside each clause, group words that belong together. Each "word_group" is in {phrase_lang_name}. One short grammar note per group in {expl_lang_name}—keep explanations brief."""
    else:
        task_rules = f"""Analyse the phrase in the section below the delimiter.

Split into sensible grammatical groups (not necessarily by clause). Each "word_group" in {phrase_lang_name}. One short grammar note per group in {expl_lang_name}—keep explanations brief."""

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
) -> str:
    """Trailing suffix: surface form only (most variable field last)."""
    phrase_code = phrase_language_code.lower()
    phrase_lang_name = LANGUAGE_CODE_TO_NAME.get(phrase_code, phrase_code.upper())
    kind = (entry_kind or "phrase").strip().lower()
    text = phrase.strip()
    if kind == "word":
        return f"Headword ({phrase_lang_name}): \"{text}\""
    if kind == "sentence":
        return f"Sentence ({phrase_lang_name}): \"{text}\""
    return f"Phrase ({phrase_lang_name}): \"{text}\""


def build_grammar_breakdown_user_prompt(
    phrase: str,
    phrase_language_code: str,
    explanation_language_code: str,
    entry_kind: str,
) -> str:
    """Full user prompt: static rules first, delimiter, then headword/phrase/sentence text."""
    static_prefix = build_grammar_breakdown_static_user_prefix(
        entry_kind=entry_kind,
        phrase_language_code=phrase_language_code,
        explanation_language_code=explanation_language_code,
    )
    dynamic_suffix = build_grammar_breakdown_dynamic_user_suffix(
        phrase,
        entry_kind=entry_kind,
        phrase_language_code=phrase_language_code,
    )
    return f"{static_prefix}{_GRAMMAR_BREAKDOWN_SOURCE_DELIM}{dynamic_suffix}"


def generate_word_grammar_features_prompt(
    phrase: str,
    phrase_language_code: str,
    explanation_language_code: str,
) -> str:
    """
    Prompt for dictionary headwords: up to 3 interesting features, labels + explanations in
    the explanation (user/native) language only, about the headword in phrase_language.
    JSON keys: feature, explanation.
    """
    return build_grammar_breakdown_user_prompt(
        phrase,
        phrase_language_code,
        explanation_language_code,
        entry_kind="word",
    )


def generate_phrase_sentence_grammar_breakdown_prompt(
    phrase: str,
    phrase_language_code: str,
    explanation_language_code: str,
    entry_kind: str | None = None,
) -> str:
    """
    Prompt for multi-word phrases and sentences: lemma-language chunks + explanations in the
    user's language. JSON keys: word_group, explanation.
    Sentences: emphasize clause-by-clause breakdown; phrases: sensible grammatical groups.
    """
    kind = (entry_kind or "phrase").strip().lower()
    if kind not in ("phrase", "sentence"):
        kind = "phrase"
    return build_grammar_breakdown_user_prompt(
        phrase,
        phrase_language_code,
        explanation_language_code,
        entry_kind=kind,
    )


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
