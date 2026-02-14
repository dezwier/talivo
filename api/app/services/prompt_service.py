"""
Service for generating LLM prompts.
"""
from typing import Optional


def generate_lemma_system_instruction(
    term: str,
    description: Optional[str] = None,
) -> str:
    """
    Generate the system instruction for lemma generation.
    Focus: translate the phrase, add IPA, add description. Reusable for multiple languages.

    Args:
        term: The phrase to translate
        description: Optional context for disambiguation

    Returns:
        The system instruction string
    """
    context = f"Term: {term}"
    if description:
        context += f"\nDescription/Context: {description}\n\nUse ONLY this meaning for your translation and description."
    else:
        context += "\nInfer one clear meaning for the phrase."

    return f"""You are a language learning assistant. For the given phrase, you will be asked for a target language. Your task is to return only:
1. **Translation** – the phrase in the target language (natural, idiomatic)
2. **IPA** – pronunciation in standard IPA symbols
3. **Description** – in the target language: what the phrase means or expresses, in simple terms. Do NOT repeat or quote the phrase; describe the meaning in different, simpler words. Write naturally in the target language.

{context}

Return only valid JSON in the format specified in the user message. No markdown, no explanations."""


def generate_lemma_user_prompt(target_language: str) -> str:
    """
    Generate the user prompt for a specific target language.
    Asks only for translation, IPA, and description.

    Args:
        target_language: Target language code to translate to

    Returns:
        The user prompt string
    """
    return f"""Translate to {target_language.upper()} and return ONLY valid JSON (no markdown, no explanations):
{{
  "term": "translation in {target_language.upper()}",
  "ipa": "pronunciation in standard IPA symbols, or null",
  "description": "what the phrase means or expresses, in {target_language.upper()}, in simple terms—do not repeat the phrase"
}}"""


def generate_lemma_prompt(
    term: str,
    target_language: str,
    description: Optional[str] = None,
) -> tuple[str, str]:
    """
    Generate both system instruction and user prompt for lemma generation.
    This is a convenience function that returns both for single-call scenarios.
    
    Args:
        term: The term to translate (can be a single word, phrase, or full sentence)
        target_language: Target language code to translate to
        description: Optional description/context for the term
        
    Returns:
        Tuple of (system_instruction, user_prompt)
    """
    system_instruction = generate_lemma_system_instruction(
        term=term,
        description=description,
    )
    
    user_prompt = generate_lemma_user_prompt(target_language=target_language)
    
    return system_instruction, user_prompt

