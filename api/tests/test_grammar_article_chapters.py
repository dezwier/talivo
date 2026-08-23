"""Chapter split must match the Dart pager so quiz `chapter` indexes stay aligned."""
from app.services.grammar_catalog_service.chapters import split_grammar_article_chapters


def test_no_heading_yields_a_single_chapter_and_empty_preamble():
    markdown = "Articles are small words that mark definiteness."
    split = split_grammar_article_chapters(markdown)
    assert split.preamble == ""
    assert split.chapters == [markdown]


def test_h2_sections_become_chapters_and_keep_their_heading_line():
    markdown = """
## Forms

Le and la agree with gender.

## Usage

Use the article with unique nouns.
"""
    split = split_grammar_article_chapters(markdown)
    assert split.preamble == ""
    assert len(split.chapters) == 2
    assert split.chapters[0].startswith("## Forms")
    assert "Le and la agree" in split.chapters[0]
    assert split.chapters[1].startswith("## Usage")


def test_text_before_the_first_heading_is_preamble_not_a_chapter():
    markdown = """
A short opener about articles.

## Forms

Le and la.
"""
    split = split_grammar_article_chapters(markdown)
    assert split.preamble == "A short opener about articles."
    assert len(split.chapters) == 1
    assert split.chapters[0].startswith("## Forms")


def test_duplicate_h1_title_is_not_a_chapter():
    markdown = """
# Definite articles

Opening blurb.

## Forms

Le and la.
"""
    split = split_grammar_article_chapters(markdown, article_title="Definite articles")
    assert split.preamble == "Opening blurb."
    assert len(split.chapters) == 1
    assert split.chapters[0].startswith("## Forms")
    assert "# Definite articles" not in "".join(split.chapters)


def test_empty_markdown_yields_no_chapters():
    split = split_grammar_article_chapters("   \n")
    assert split.preamble == ""
    assert split.chapters == []


def test_h3_headings_also_split_chapters():
    markdown = """
### One

aaa

### Two

bbb
"""
    split = split_grammar_article_chapters(markdown)
    assert len(split.chapters) == 2
    assert split.chapters[0].startswith("### One")
    assert split.chapters[1].startswith("### Two")
