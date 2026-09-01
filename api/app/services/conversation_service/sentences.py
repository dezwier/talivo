"""Split streamed Talks replies into speakable sentences."""
from __future__ import annotations

import re

_SENTENCE_END = re.compile(r"([.!?。！？…]+)(\s+|$)")


def take_complete_sentences(buffer: str) -> tuple[list[str], str]:
    """Pop complete sentences from `buffer`. Remainder stays in the leftover string."""
    if not (buffer or "").strip():
        return [], buffer or ""
    complete: list[str] = []
    start = 0
    for match in _SENTENCE_END.finditer(buffer):
        end = match.end()
        piece = buffer[start:end].strip()
        if piece:
            complete.append(piece)
        start = end
    leftover = buffer[start:]
    return complete, leftover
