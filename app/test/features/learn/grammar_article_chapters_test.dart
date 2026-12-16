import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/grammar_article_chapters.dart';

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

  test('chapter steps: heading becomes the title, each paragraph a step', () {
    final steps = splitGrammarArticleChapterSteps(
      '## Forms\n\nFirst idea.\n\nSecond idea.\nSame paragraph.\n\nThird.',
    );
    expect(steps.title, 'Forms');
    expect(steps.steps, [
      'First idea.',
      'Second idea.\nSame paragraph.',
      'Third.',
    ]);
  });

  test('chapter steps: a table joins the paragraph that introduces it', () {
    final steps = splitGrammarArticleChapterSteps(
      '## Forms\n\nThe forms:\n\n| a | b |\n|---|---|\n| il | la |\n\nAfter.',
    );
    expect(steps.steps, hasLength(2));
    expect(steps.steps.first, startsWith('The forms:'));
    expect(steps.steps.first, contains('| il | la |'));
    expect(steps.steps.last, 'After.');
  });

  test(
      'chapter steps: list blocks stay together, a sub-heading joins what follows',
      () {
    final steps = splitGrammarArticleChapterSteps(
      'Intro.\n\n- one\n\n- two\n\n#### Note\n\nWatch out.',
    );
    expect(steps.title, '');
    expect(steps.steps, [
      'Intro.',
      '- one\n\n- two',
      '#### Note\n\nWatch out.',
    ]);
  });

  test('chapter steps: a heading-only chapter has no steps', () {
    final steps = splitGrammarArticleChapterSteps('## Empty');
    expect(steps.title, 'Empty');
    expect(steps.steps, isEmpty);
  });

  test('lesson minutes count words and questions, at least one', () {
    expect(estimateGrammarArticleMinutes('Short.'), 1);
    final long = List.filled(540, 'word').join(' ');
    expect(estimateGrammarArticleMinutes(long), 3);
    expect(estimateGrammarArticleMinutes(long, questionCount: 6), 5);
  });
}
