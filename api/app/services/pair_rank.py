"""How language pairs no user has are ranked, everywhere: vocab breakdowns and theory, the admin's
rows, its buttons and the nightly jobs' ties."""

from __future__ import annotations


def pair_reach(learning_speakers: int, native_speakers: int) -> tuple[int, int]:
    """Bigger comes first. The speakers of both languages count (their product), so French and
    Italian come before a small language's speakers learning Mandarin; ranked on one language only,
    its pairs with every other language would fill the top. The two directions of one pair: the
    language more people speak is learnt first. A language with unknown speakers ranks last."""
    return int(learning_speakers) * int(native_speakers), int(learning_speakers)
