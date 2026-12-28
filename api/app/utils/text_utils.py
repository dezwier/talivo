"""
Text utility functions.
"""
import re


def strip_emojis(text: str) -> str:
    """
    Remove emoji and emoji-related characters from text.
    Use before sending phrases to TTS/audio APIs that cannot speak emojis.

    Args:
        text: The text to strip

    Returns:
        Text with emojis removed; surrounding spaces collapsed and trimmed.
    """
    if not text:
        return text
    # Emoji and symbol ranges (comprehensive set for Unicode emoji).
    # NOTE: Do NOT use broad ranges like U+24C2-U+1F251 - that wrongly strips
    # CJK/Japanese (Kanji U+4E00-U+9FFF, Hiragana U+3040-U+309F, Katakana U+30A0-U+30FF).
    emoji_pattern = re.compile(
        "["
        "\U0001F600-\U0001F64F"  # emoticons
        "\U0001F300-\U0001F5FF"  # symbols & pictographs
        "\U0001F680-\U0001F6FF"  # transport & map
        "\U0001F1E0-\U0001F1FF"  # flags
        "\U00002702-\U000027B0"
        "\U0001F200-\U0001F251"  # enclosed ideographic (squared kana etc) - NOT 24C2-1F251!
        "\U0001F900-\U0001F9FF"  # supplemental symbols (e.g. 🤖)
        "\U0001FA00-\U0001FA6F"
        "\U0001FA70-\U0001FAFF"
        "\U00002600-\U000026FF"  # misc symbols
        "\U00002700-\U000027BF"
        "\u200D"  # zero-width joiner (used in composite emoji)
        "\uFE0F"  # variation selector (emoji presentation)
        "\u2600-\u26FF"
        "\u2700-\u27BF"
        "]+",
        flags=re.UNICODE,
    )
    stripped = emoji_pattern.sub("", text)
    # Collapse multiple spaces and trim
    return " ".join(stripped.split()).strip()


def ensure_capitalized(text: str) -> str:
    """
    Ensure the first letter is capitalized while preserving the rest of the case.
    If text is empty, return as is.

    Args:
        text: The text to capitalize

    Returns:
        Text with first letter capitalized
    """
    if not text:
        return text
    return text[0].upper() + text[1:] if len(text) > 0 else text


def ensure_description_capitalized(text: str) -> str:
    """Ensure learner-facing descriptions/definitions start with a capital letter."""
    if not text:
        return text
    chars = list(text)
    for index, char in enumerate(chars):
        if char.isalpha() and char.islower():
            chars[index] = char.upper()
            return "".join(chars)
        if char.isalpha():
            return text
    return text


def iter_word_tokens(term: str | None):
    """Yield lowercased word tokens from lemma default text.

    Splits on whitespace and apostrophes (same rule as unique-word stats).
    Empty tokens after strip are skipped.
    """
    if not term:
        return
    for word in re.split(r"[\s']+", term):
        trimmed = word.strip().lower()
        if trimmed:
            yield trimmed


def normalize_lemma_term(term: str) -> str:
    """
    Normalize a lemma term by trimming leading and trailing dots (.) and whitespace.
    Other symbols like question marks, exclamation marks, etc. are preserved.

    Args:
        term: The term to normalize

    Returns:
        Normalized term with leading/trailing dots and whitespace removed
    """
    if not term:
        return term

    # Strip leading and trailing whitespace first
    normalized = term.strip()

    # Strip leading dots
    while normalized.startswith('.'):
        normalized = normalized[1:]

    # Strip trailing dots
    while normalized.endswith('.'):
        normalized = normalized[:-1]

    # Strip any remaining leading/trailing whitespace that might have been exposed
    normalized = normalized.strip()

    return normalized


# The full stop of each script: Latin and Cyrillic, CJK, Devanagari, Armenian, Ethiopic, Burmese,
# Urdu, Khmer.
FINAL_STOPS = ".。｡।։።။۔។"


def without_final_stop(text: str) -> str:
    """``text`` without the one full stop it ends in; an ellipsis ("..", "…") is left."""
    trimmed = (text or "").rstrip()
    if not trimmed or trimmed[-1] not in FINAL_STOPS or trimmed.endswith(".."):
        return text
    return trimmed[:-1].rstrip()
