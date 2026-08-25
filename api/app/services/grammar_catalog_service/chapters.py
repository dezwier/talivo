"""Split grammar-article markdown into intro preamble + chapter bodies.

Mirrors app/lib/.../grammar_article_chapters.dart so quiz `chapter` indexes match
the Flutter pager.
"""
from __future__ import annotations

import re
from dataclasses import dataclass

_ATX_HEADING = re.compile(r"^ {0,3}(#{1,3})[ \t]+(.+?)[ \t]*#*[ \t]*$")


@dataclass(frozen=True)
class GrammarArticleChapterSplit:
    """Markdown before the first subtitle heading, then one body per heading."""

    preamble: str
    chapters: list[str]


def split_grammar_article_chapters(
    markdown: str,
    *,
    article_title: str | None = None,
) -> GrammarArticleChapterSplit:
    """Split [markdown] on ATX headings (`#`–`###`).

    Text before the first heading is preamble. A leading H1 whose text matches
    [article_title] is not treated as a chapter. With no headings, the whole
    body is a single chapter and preamble is empty.
    """
    text = (markdown or "").replace("\r\n", "\n")
    if not text.strip():
        return GrammarArticleChapterSplit(preamble="", chapters=[])

    lines = text.split("\n")
    heading_indexes = [i for i, line in enumerate(lines) if _ATX_HEADING.match(line)]

    if not heading_indexes:
        return GrammarArticleChapterSplit(preamble="", chapters=[text.strip()])

    indexes = list(heading_indexes)
    title = (article_title or "").strip()
    if title:
        first_match = _ATX_HEADING.match(lines[indexes[0]])
        if (
            first_match is not None
            and len(first_match.group(1)) == 1
            and first_match.group(2).strip().lower() == title.lower()
        ):
            indexes = indexes[1:]

    if not indexes:
        dropped_first = heading_indexes[0]
        before = "\n".join(lines[:dropped_first]).strip()
        after = "\n".join(lines[dropped_first + 1 :]).strip() if dropped_first + 1 < len(lines) else ""
        if not after:
            return GrammarArticleChapterSplit(preamble=before, chapters=[])
        return GrammarArticleChapterSplit(preamble=before, chapters=[after])

    first_chapter_line = indexes[0]
    preamble = "\n".join(lines[:first_chapter_line]).strip()
    cleaned_preamble = _strip_duplicate_title_heading(preamble, article_title=title)

    chapters: list[str] = []
    for i, start in enumerate(indexes):
        end = indexes[i + 1] if i + 1 < len(indexes) else len(lines)
        chunk = "\n".join(lines[start:end]).strip()
        if chunk:
            chapters.append(chunk)

    return GrammarArticleChapterSplit(preamble=cleaned_preamble, chapters=chapters)


def _strip_duplicate_title_heading(preamble: str, *, article_title: str) -> str:
    if not preamble or not article_title:
        return preamble
    kept: list[str] = []
    for line in preamble.split("\n"):
        match = _ATX_HEADING.match(line)
        if (
            match is not None
            and len(match.group(1)) == 1
            and match.group(2).strip().lower() == article_title.lower()
        ):
            continue
        kept.append(line)
    return "\n".join(kept).strip()


def format_chapters_for_prompt(
    text: str,
    *,
    article_title: str,
) -> tuple[str, int]:
    """Label preamble as chapter 0 and body sections as 1..n for the quiz prompt."""
    split = split_grammar_article_chapters(text, article_title=article_title)
    parts: list[str] = []
    if split.preamble.strip():
        parts.append(f"Chapter 0 (intro/preamble):\n{split.preamble.strip()}")
    for i, chapter in enumerate(split.chapters, start=1):
        parts.append(f"Chapter {i}:\n{chapter.strip()}")
    body = "\n\n".join(parts) if parts else (text or "").strip()
    return body, len(split.chapters)
