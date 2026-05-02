"""
Service for generating LLM prompts.
"""
from typing import Optional

# Map language code (as stored in DB) to full language name.
# Used in prompts so the model clearly understands the target language (e.g. Estonian not Ewe for "ee").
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


def generate_lemma_system_instruction(
    term: str,
    description: Optional[str] = None,
    attribution: Optional[str] = None,
    topic_description: Optional[str] = None,
    has_gender: bool = False,
    has_multiple_articles: bool = False,
) -> str:
    """
    Generate the system instruction for lemma generation.
    Translate the phrase only; description/attribution/topic_description are context for disambiguation.

    Args:
        term: The phrase to translate
        description: Optional context (e.g. concept description)
        attribution: Optional context (e.g. photo credit, citation source)
        topic_description: Optional topic context (e.g. topic island description)

    Returns:
        The system instruction string
    """
    context = f"Term: {term}"
    if description or attribution:
        parts = []
        if description:
            parts.append(description.strip())
        if attribution:
            parts.append(f"(Attribution: {attribution.strip()})")
        context += f"\nContext (use only to disambiguate meaning; do not translate): {' '.join(parts)}"
    else:
        context += "\nInfer one clear meaning for the phrase."
    if topic_description and topic_description.strip():
        context += f"\nTopic context (use only to disambiguate or align style): {topic_description.strip()}"

    word_field_lines = [
        "- `pos`: canonical part-of-speech name in English, lowercase",
    ]
    if has_gender:
        word_field_lines.append(
            "- `gender`: one of [masculine, feminine, neuter, common, uter, animate, inanimate, personal, impersonal, virile, nonvirile, human, nonhuman, other], or null when not applicable"
        )
    if has_multiple_articles:
        word_field_lines.append(
            "- `article`: canonical definite article for the word, lowercase, or null when not applicable"
        )
    word_field_lines.append(
        "- `example_sentence`: short and clear sentence in the target language showing usage"
    )
    word_field_lines_str = "\n".join(word_field_lines)

    return f"""You are a language learning assistant. For the given phrase, you will be asked for a target language. Return only:
1. **Translation** – the phrase in the target language (literal but natural).
2. **IPA** – pronunciation in standard IPA symbols
3. **Description** – in the target language:
   - if `entry_kind` is `word`: write a professional but clear dictionary-like definition of the translated headword for language learners.
   - if `entry_kind` is `phrase` or `sentence`: write one or two full sentences (about 25 words max total) for language learners that explain grammar (e.g. case, aspect, word order, particles, agreement), not lexical meaning only.

{context}

Additionally classify the translated lemma with `entry_kind`:
- `word`: canonical dictionary headword
- `phrase`: multi-word unit that is not a full predication
- `sentence`: full predication (statement, question, command, exclamation)

When `entry_kind` is `word`, also return `lemma_word` with:
{word_field_lines_str}
- IMPORTANT: for `word`, `scripts[].text` must be the bare dictionary headword only. Never include any article/determiner in `scripts[].text`.

When `entry_kind` is not `word`, return `lemma_word` as null.

Return only valid JSON as in the user message. No markdown, no explanations."""


def generate_lemma_user_prompt(
    target_language: str,
    scripts: list[dict[str, object]],
    has_gender: bool = False,
    has_multiple_articles: bool = False,
) -> str:
    """
    Generate the user prompt for a specific target language.
    Asks for all requested scripts, plus IPA and description.
    Uses full language name (e.g. Estonian) plus code to avoid ambiguity (e.g. ee = Estonian, not Ewe).

    Args:
        target_language: Target language code to translate to (e.g. 'ee', 'en')
        scripts: Ordered script metadata with keys:
            script_code, script_name, script_type, is_default

    Returns:
        The user prompt string
    """
    code = target_language.lower()
    name = LANGUAGE_CODE_TO_NAME.get(code, code.upper())
    language_spec = f"{name} (language code: {code})"
    ipa_instruction = (
        "IPA for how the Elvish word/phrase is pronounced (standard IPA symbols)"
        if code == "ev"
        else "pronunciation in standard IPA symbols"
    )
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
    script_lines_str = ",\n".join(script_lines)
    lemma_word_lines = [
        '    "pos": "canonical part-of-speech name in English, lowercase"',
    ]
    if has_gender:
        lemma_word_lines.append(
            '    "gender": "masculine | feminine | neuter | common | uter | animate | inanimate | personal | impersonal | virile | nonvirile | human | nonhuman | other | null"'
        )
    if has_multiple_articles:
        lemma_word_lines.append(
            '    "article": "canonical definite article in lowercase, or null"'
        )
    lemma_word_lines.append(
        f'    "example_sentence": "short and clear usage sentence in {name}"'
    )
    lemma_word_lines_str = ",\n".join(lemma_word_lines)
    capability_rules = []
    if has_gender:
        capability_rules.append(
            "- For `lemma_word.gender`, use only the listed allowed values or null."
        )
    if has_multiple_articles:
        capability_rules.append(
            "- Keep `lemma_word.article` lowercase and definite; use null where not applicable."
        )
    capability_rules_str = "\n".join(capability_rules)

    return f"""Translate to {language_spec} and return ONLY valid JSON (no markdown, no explanations):
{{
  "scripts": [
{script_lines_str}
  ],
  "ipa": "{ipa_instruction}",
  "description": "in {name}: if entry_kind=word, a professional but clear dictionary-like definition of the headword; if entry_kind=phrase or sentence, one or two short learner-facing sentences (about 25 words max total) explaining a grammatical feature of the phrase",
  "entry_kind": "word | phrase | sentence",
  "lemma_word": {{
{lemma_word_lines_str}
  }}
}}

Rules:
- Return one row for each requested script_code.
- Keep script_code values exactly as requested.
- Ensure each text is non-empty and written in that script.
- The default script is "{default_script_code}".
- Set `entry_kind` strictly to `word`, `phrase`, or `sentence`.
- Use `word` only for canonical dictionary headwords.
- Use `phrase` for non-sentence multi-word expressions.
- Use `sentence` for full predications (including questions/commands).
- When `entry_kind` is `word`, return a non-null `lemma_word` object.
- For `entry_kind = word`, keep each `scripts[].text` as the bare headword only (no leading articles/determiners).
- For `entry_kind = word`, `description` must be a learner-friendly dictionary definition of the headword in {name} (professional and clear, about the same length as non-word descriptions).
- When `entry_kind` is `phrase` or `sentence`, return `"lemma_word": null`.
- For `entry_kind = phrase` or `sentence`, `description` must stay grammar-focused (do not define lexical meaning only).
{capability_rules_str}
- Keep `lemma_word.pos` in English lowercase. Preferred values: noun, proper noun, pronoun, verb, adjective, adverb, adposition, determiner, article, numeral, conjunction, particle, interjection, auxiliary, modal verb, classifier, other.
"""


def generate_word_grammar_features_prompt(
    phrase: str,
    phrase_language_code: str,
    explanation_language_code: str,
) -> str:
    """
    Prompt for dictionary headwords: up to 3 interesting features, labels + explanations in
    the explanation (user) language. JSON keys: feature, explanation.
    """
    phrase_code = phrase_language_code.lower()
    expl_code = explanation_language_code.lower()
    phrase_lang_name = LANGUAGE_CODE_TO_NAME.get(phrase_code, phrase_code.upper())
    expl_lang_name = LANGUAGE_CODE_TO_NAME.get(expl_code, expl_code.upper())

    json_footer = f"""Return ONLY a valid JSON array. No markdown, no code fences, no other text. Each element must have exactly two keys: "feature" (string, a short heading in {expl_lang_name}) and "explanation" (string, exactly one sentence in {expl_lang_name}).

Return between 1 and 3 elements. Do not return more than 3.

Example format:
[{{"feature": "...", "explanation": "..."}}, {{"feature": "...", "explanation": "..."}}]"""

    return f"""You are a language learning assistant. The following is a dictionary headword (a single word in {phrase_lang_name}), not a full sentence.

Headword: "{phrase}"

Task:
Pick the most useful highlights for a learner (at most 3). Choose whatever applies most to this word and language—do not force unrelated categories. Possible angles include (use only when relevant):
- plural form or other inflection pattern
- conjugation pattern (if it is a verb)
- etymology or word family / derivation
- false friends or likely confusion with another language
- diminutive / augmentative or similar morphology (if the language uses it)
- register (formal, informal, slang, technical, etc.)
- typical preposition(s) or construction (especially for verbs)
- usage note (collocation, fixed expression, pragmatic nuance)
- gender or noun class, agreement, or other language-specific grammar

For each highlight, "feature" must be a concise, learner-friendly label in {expl_lang_name} (like a section title). "explanation" must be exactly one clear sentence in {expl_lang_name}. Both must be in {expl_lang_name}, not in {phrase_lang_name}.

Stay informative; do not replace a full dictionary definition.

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

    json_footer = f"""Return ONLY a valid JSON array. No markdown, no code fences, no other text. Each element must have exactly two keys: "word_group" (string, the chunk in {phrase_lang_name}) and "explanation" (string, one sentence in {expl_lang_name}).

Example format:
[{{"word_group": "...", "explanation": "..."}}, {{"word_group": "...", "explanation": "..."}}]"""

    kind = (entry_kind or "").strip().lower()
    if kind == "sentence":
        task_block = f"""Text (in {phrase_lang_name}): "{phrase}"

Tasks:
1. This is a full sentence. Break it down by clause when it has more than one clause (main clause vs subordinate clauses, etc.); within each clause, group words that belong together grammatically (each "word_group" is one such chunk in {phrase_lang_name}).
2. For each word group, write exactly one short sentence in {expl_lang_name} that explains the grammar and meaning of that group (e.g. case, tense, particle, word order, agreement). Be concise."""

    else:
        task_block = f"""Phrase (in {phrase_lang_name}): "{phrase}"

Tasks:
1. Split the phrase into sensible grammatical groups (each group can be one word or a small phrase that belongs together). Keep each "word_group" in {phrase_lang_name}. Do not force a multi-clause analysis—this is not necessarily a full sentence.
2. For each word group, write exactly one short sentence in {expl_lang_name} that explains the grammar and meaning of that group in simple terms. Be concise."""

    return f"""You are a language learning assistant. Break down the following text grammatically.

{task_block}

{json_footer}"""


def generate_ipa_from_phrase_prompt(phrase: str, target_language: str) -> str:
    """
    Generate prompt for IPA-only output from a phrase in target language.
    Returns strict JSON with a single `ipa` key.
    """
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

Phrase:
"{phrase}"

Return ONLY valid JSON (no markdown, no explanations):
{{
  "ipa": "IPA pronunciation for the phrase"
}}"""


def generate_description_from_phrase_prompt(phrase: str, target_language: str) -> str:
    """
    Generate prompt for description-only output from a phrase in target language.
    Returns strict JSON with a single `description` key.
    """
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

Phrase:
"{phrase}"

Return ONLY valid JSON (no markdown, no explanations):
{{
  "description": "In {name}, one or two short sentences explaining a grammatical feature of the phrase"
}}"""
