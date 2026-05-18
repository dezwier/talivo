"""
Service for generating LLM prompts.
"""
from app.services.lemma_generation_context import LemmaGenerationContext

# Map language code (as stored in DB) to full language name.
LANGUAGE_CODE_TO_NAME = {
    "ar": "Arabic",
    "de": "German",
    "da": "Danish",
    "ee": "Estonian",
    "ev": "Sindarin (Elvish from J.R.R. Tolkien's Lord of the Rings, Romanized Latin script)",
    "el": "Greek",
    "en": "English (British)",
    "es": "Spanish",
    "fi": "Finnish",
    "fr": "French",
    "hi": "Hindi",
    "is": "Icelandic",
    "it": "Italian",
    "jp": "Japanese",
    "lt": "Lithuanian",
    "lv": "Latvian",
    "nl": "Dutch (Flemish)",
    "no": "Norwegian",
    "pl": "Polish",
    "pt": "Portuguese",
    "ro": "Romanian",
    "sv": "Swedish",
    "th": "Thai",
    "tr": "Turkish",
    "uk": "Ukrainian",
    "zh": "Mandarin Chinese",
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
    for script in scripts:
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
    lines.append(f'    "example_sentence": "short usage sentence in {language_name}"')
    return ",\n".join(lines)


def _capability_rules(*, has_gender: bool, has_multiple_articles: bool) -> str:
    rules = []
    if has_gender:
        rules.append("- For lemma_word.gender, use only the listed allowed values or null.")
    if has_multiple_articles:
        rules.append("- Keep lemma_word.article lowercase and definite; use null where not applicable.")
    return "\n".join(rules)


def generate_lemma_system_instruction(context: LemmaGenerationContext) -> str:
    """Source context only; JSON shape and rules live in the user prompt."""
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


def generate_lemma_user_prompt(
    target_language: str,
    scripts: list[dict[str, object]],
    context: LemmaGenerationContext,
    *,
    has_gender: bool = False,
    has_multiple_articles: bool = False,
) -> str:
    """Generate the user prompt for a specific target language."""
    code = target_language.lower()
    name = LANGUAGE_CODE_TO_NAME.get(code, code.upper())
    language_spec = f"{name} (language code: {code})"
    ipa_instruction = (
        "IPA for how the Elvish word/phrase is pronounced (standard IPA symbols)"
        if code == "ev"
        else "pronunciation in standard IPA symbols"
    )
    script_lines_str, default_script_code = _format_script_json_lines(scripts)
    capability_rules_str = _capability_rules(
        has_gender=has_gender,
        has_multiple_articles=has_multiple_articles,
    )

    if context.is_word:
        pos_hint = _pos_hint(context)
        pos_rule = (
            f"\n- Set lemma_word.pos to `{pos_hint}` unless the target language requires a more specific English POS label from the allowed list."
            if pos_hint
            else ""
        )
        example_rule = (
            "\n- Base lemma_word.example_sentence on the English example when possible, but write it entirely in the target language."
            if context.example_sentence
            else ""
        )
        lemma_word_lines_str = _lemma_word_json_lines(
            name,
            has_gender=has_gender,
            has_multiple_articles=has_multiple_articles,
        )
        return f"""Translate the English dictionary word to {language_spec} and return ONLY valid JSON (no markdown, no explanations):
{{
  "scripts": [
{script_lines_str}
  ],
  "ipa": "{ipa_instruction}",
  "description": "learner-friendly dictionary definition in {name}",
  "lemma_word": {{
{lemma_word_lines_str}
  }}
}}

Rules:
- Return one row for each requested script_code; keep script_code values exactly as requested.
- The default script is "{default_script_code}".
- Keep each scripts[].text as the bare headword only (no leading articles/determiners).
- description must define the translated headword for learners and start with a capital letter.{pos_rule}{example_rule}
{capability_rules_str}
- Keep lemma_word.pos in English lowercase. Preferred values: noun, proper noun, pronoun, verb, adjective, adverb, adposition, determiner, article, numeral, conjunction, particle, interjection, auxiliary, modal verb, classifier, other.
"""

    return f"""Translate to {language_spec} and return ONLY valid JSON (no markdown, no explanations):
{{
  "scripts": [
{script_lines_str}
  ],
  "ipa": "{ipa_instruction}",
  "description": "in {name}, one or two short learner-facing sentences (about 25 words max total) explaining a grammatical feature of the phrase"
}}

Rules:
- Return one row for each requested script_code; keep script_code values exactly as requested.
- The default script is "{default_script_code}".
- Do not return lemma_word.
- description must stay grammar-focused (do not define lexical meaning only) and start with a capital letter.
{capability_rules_str}
"""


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
    phrase_code = phrase_language_code.lower()
    expl_code = explanation_language_code.lower()
    phrase_lang_name = LANGUAGE_CODE_TO_NAME.get(phrase_code, phrase_code.upper())
    expl_lang_name = LANGUAGE_CODE_TO_NAME.get(expl_code, expl_code.upper())

    json_footer = f"""Return ONLY valid JSON: an array of 1–3 objects. Keys per object: "feature" (short label), "explanation" (one brief sentence). No markdown.

[{{"feature": "...", "explanation": "..."}}, ...]"""

    return f"""You write grammar notes for a learner. The headword is in {phrase_lang_name}; the learner reads every note in {expl_lang_name} only.

Headword ({phrase_lang_name}): "{phrase}"

Up to 3 bullets. BOTH "feature" and "explanation" must be written entirely in {expl_lang_name} (same language for the short title and the sentence). Describe grammar of this {phrase_lang_name} word (e.g. plural/inflection, verb pattern, gender/class, register, false friends, collocation, morphology)—omit the rest.

Rules:
- Do not draft "feature" or "explanation" in {phrase_lang_name}; both fields are learner-facing text in {expl_lang_name} only. You may quote the headword or a tiny morphological fragment inside "explanation" when necessary.

{json_footer}"""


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
    phrase_code = phrase_language_code.lower()
    expl_code = explanation_language_code.lower()
    phrase_lang_name = LANGUAGE_CODE_TO_NAME.get(phrase_code, phrase_code.upper())
    expl_lang_name = LANGUAGE_CODE_TO_NAME.get(expl_code, expl_code.upper())

    json_footer = f"""Return ONLY valid JSON: an array of objects with "word_group" (chunk in {phrase_lang_name}) and "explanation" (one brief sentence in {expl_lang_name}). No markdown.

[{{"word_group": "...", "explanation": "..."}}, ...]"""

    kind = (entry_kind or "").strip().lower()
    if kind == "sentence":
        task_block = f"""Sentence ({phrase_lang_name}): "{phrase}"

Split by clause if there is more than one; inside each clause, group words that belong together. Each "word_group" is in {phrase_lang_name}. One short grammar note per group in {expl_lang_name}—keep explanations brief."""

    else:
        task_block = f"""Phrase ({phrase_lang_name}): "{phrase}"

Split into sensible grammatical groups (not necessarily by clause). Each "word_group" in {phrase_lang_name}. One short grammar note per group in {expl_lang_name}—keep explanations brief."""

    swap_guard = (
        f"Critical: do not swap JSON columns—\"word_group\" must be only {phrase_lang_name} "
        f"(fragments from the phrase); each \"explanation\" must be a full grammar note in "
        f"{expl_lang_name} only (the learner's language for notes), not in {phrase_lang_name}.\n\n"
    )

    return f"""{task_block}

{swap_guard}{json_footer}"""


def generate_ipa_from_phrase_prompt(phrase: str, target_language: str) -> str:
    """Generate prompt for IPA-only output from a phrase in target language."""
    code = target_language.lower()
    name = LANGUAGE_CODE_TO_NAME.get(code, code.upper())
    language_spec = f"{name} (language code: {code})"
    ipa_instruction = (
        "Use the pronunciation standard used for Sindarin (Elvish) written in Romanized Latin script."
        if code == "ev"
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
