import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_chapters.dart';

void main() {
  test('no heading yields a single chapter and empty preamble', () {
    const markdown = 'Articles are small words that mark definiteness.';
    final split = splitGrammarArticleChapters(markdown);
    expect(split.preamble, isEmpty);
    expect(split.chapters, [markdown]);
  });

  test('## sections become chapters and keep their heading line', () {
    const markdown = '''
## Forms

Le and la agree with gender.

## Usage

Use the article with unique nouns.
''';
    final split = splitGrammarArticleChapters(markdown);
    expect(split.preamble, isEmpty);
    expect(split.chapters, hasLength(2));
    expect(split.chapters[0], startsWith('## Forms'));
    expect(split.chapters[0], contains('Le and la agree'));
    expect(split.chapters[1], startsWith('## Usage'));
  });

  test('text before the first heading is preamble, not a chapter', () {
    const markdown = '''
A short opener about articles.

## Forms

Le and la.
''';
    final split = splitGrammarArticleChapters(markdown);
    expect(split.preamble, 'A short opener about articles.');
    expect(split.chapters, hasLength(1));
    expect(split.chapters.first, startsWith('## Forms'));
  });

  test('duplicate H1 title is not a chapter', () {
    const markdown = '''
# Definite articles

Opening blurb.

## Forms

Le and la.
''';
    final split = splitGrammarArticleChapters(
      markdown,
      articleTitle: 'Definite articles',
    );
    expect(split.preamble, 'Opening blurb.');
    expect(split.chapters, hasLength(1));
    expect(split.chapters.first, startsWith('## Forms'));
    expect(split.chapters.join(), isNot(contains('# Definite articles')));
  });

  test('empty markdown yields no chapters', () {
    final split = splitGrammarArticleChapters('   \n');
    expect(split.preamble, isEmpty);
    expect(split.chapters, isEmpty);
  });

  test('h3 headings also split chapters', () {
    const markdown = '''
### One

aaa

### Two

bbb
''';
    final split = splitGrammarArticleChapters(markdown);
    expect(split.chapters, hasLength(2));
    expect(split.chapters[0], startsWith('### One'));
    expect(split.chapters[1], startsWith('### Two'));
  });
}
