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

    return f"""You are a language learning assistant. For the given phrase, you will be asked for a target language. Return only:
1. **Translation** – the phrase in the target language (literal but natural).
2. **IPA** – pronunciation in standard IPA symbols
3. **Description** – in the target language: one or two full sentences (about 25 words max) for language learners. Do not describe the meaning of the phrase. Instead, point out an interesting grammatical feature of the translated phrase (e.g. case, aspect, word order, particle), or give a short grammatical explanation of the translated phrase as a whole. Write in full, easy to understandsentences.

{context}

Return only valid JSON as in the user message. No markdown, no explanations."""


def generate_lemma_user_prompt(target_language: str) -> str:
    """
    Generate the user prompt for a specific target language.
    Asks only for translation, IPA, and description.
    Uses full language name (e.g. Estonian) plus code to avoid ambiguity (e.g. ee = Estonian, not Ewe).

    Args:
        target_language: Target language code to translate to (e.g. 'ee', 'en')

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
    return f"""Translate to {language_spec} and return ONLY valid JSON (no markdown, no explanations):
{{
  "term": "translation in {name}",
  "ipa": "{ipa_instruction}",
  "description": "in {name}, one or two full sentences (about 25 words max) for language learners: point out an interesting grammatical feature of the translated phrase (e.g. case, aspect, word order, particle) or give a short grammatical explanation of the translated phrase"
}}"""
