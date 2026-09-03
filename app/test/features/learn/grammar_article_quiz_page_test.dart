import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz_page.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

bool _hasItalicSpan(WidgetTester tester, String text) {
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    var found = false;
    rich.text.visitChildren((span) {
      if (span is TextSpan &&
          span.text == text &&
          span.style?.fontStyle == FontStyle.italic) {
        found = true;
      }
      return true;
    });
    if (found) return true;
  }
  return false;
}

void main() {
  testWidgets('quiz prompt and choices render markdown emphasis',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GrammarArticleQuizPage(
            question: const GrammarArticleQuizQuestion(
              id: 1,
              chapter: 1,
              type: GrammarArticleQuizType.mcq,
              prompt: 'Choose the *feminine* article',
              explain: 'Use *la* before feminine nouns.',
              choices: [
                GrammarArticleQuizChoice(id: 'a', text: '*il*'),
                GrammarArticleQuizChoice(id: 'b', text: '*la*'),
                GrammarArticleQuizChoice(id: 'c', text: 'i'),
                GrammarArticleQuizChoice(id: 'd', text: 'gli'),
              ],
              correctId: 'b',
            ),
            alreadySolved: false,
            onSolved: (_) {},
            bottomClearance: 24,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('*feminine*', findRichText: true), findsNothing);
    expect(
      find.textContaining('Choose the feminine article', findRichText: true),
      findsOneWidget,
    );
    expect(_hasItalicSpan(tester, 'feminine'), isTrue);
    expect(_hasItalicSpan(tester, 'il'), isTrue);

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-b')),
    );
    await tester.pump();

    expect(find.textContaining('*la*', findRichText: true), findsNothing);
    expect(_hasItalicSpan(tester, 'la'), isTrue);
  });

  testWidgets('quiz prompt renders learning-language backticks as badges',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GrammarArticleQuizPage(
            question: const GrammarArticleQuizQuestion(
              id: 1,
              chapter: 1,
              type: GrammarArticleQuizType.mcq,
              prompt: 'Choose the feminine article `la`',
              explain: 'Use `la` before feminine nouns.',
              choices: [
                GrammarArticleQuizChoice(id: 'a', text: 'il'),
                GrammarArticleQuizChoice(id: 'b', text: 'la'),
                GrammarArticleQuizChoice(id: 'c', text: 'i'),
                GrammarArticleQuizChoice(id: 'd', text: 'gli'),
              ],
              correctId: 'b',
            ),
            alreadySolved: false,
            onSolved: (_) {},
            bottomClearance: 24,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('grammar-article-code-badge:la')),
      findsOneWidget,
    );
    expect(find.textContaining('`la`', findRichText: true), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-b')),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('grammar-article-code-badge:la')),
      findsNWidgets(2),
    );
  });

  testWidgets('solved question shows thumbs and tapping one selects it',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GrammarArticleQuizPage(
            question: const GrammarArticleQuizQuestion(
              id: 1,
              chapter: 1,
              type: GrammarArticleQuizType.mcq,
              prompt: 'Choose the feminine article',
              explain: 'Use la before feminine nouns.',
              choices: [
                GrammarArticleQuizChoice(id: 'a', text: 'il'),
                GrammarArticleQuizChoice(id: 'b', text: 'la'),
                GrammarArticleQuizChoice(id: 'c', text: 'i'),
                GrammarArticleQuizChoice(id: 'd', text: 'gli'),
              ],
              correctId: 'b',
              articleTitle: 'Italian definite articles',
            ),
            articleTitle: 'Practice',
            alreadySolved: false,
            onSolved: (_) {},
            bottomClearance: 24,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Italian definite articles'), findsOneWidget);
    expect(find.text('Practice'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-article-title')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-prompt-card')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-up')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-b')),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-down')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-up')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-up')),
    );
    await tester.pump();

    final up = tester.widget<IconButton>(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-up')),
    );
    expect(up.icon, isA<Icon>());
    expect((up.icon as Icon).icon, Icons.thumb_up);

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-down')),
    );
    await tester.pump();

    final down = tester.widget<IconButton>(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-down')),
    );
    expect((down.icon as Icon).icon, Icons.thumb_down);
    final upAfter = tester.widget<IconButton>(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-up')),
    );
    expect((upAfter.icon as Icon).icon, Icons.thumb_up_outlined);
  });

  testWidgets(
      'close question grades with cloze matching and unlocks on success',
      (tester) async {
    var solved = false;
    await tester.pumpWidget(
      _closeQuizApp(onSolved: (value) => solved = value),
    );
    await tester.pump();

    expect(
      find.textContaining('casa è grande.', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-up')),
      findsNothing,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(
              const ValueKey<String>('grammar-article-quiz-close-submit'),
            ),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-input')),
      'il',
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-submit')),
    );
    await tester.pump();

    expect(solved, isFalse);
    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-up')),
      findsNothing,
    );

    await tester.enterText(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-input')),
      'là',
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-submit')),
    );
    await tester.pump();

    expect(solved, isTrue);
    expect(
      tester
          .widget<TextField>(
            find.byKey(
              const ValueKey<String>('grammar-article-quiz-close-input'),
            ),
          )
          .controller
          ?.text,
      'La',
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-up')),
      findsOneWidget,
    );
    expect(_hasItalicSpan(tester, 'la'), isTrue);
  });

  testWidgets('close question reveal fills the answer and unlocks as wrong',
      (tester) async {
    var solvedSucceeded = true;
    await tester.pumpWidget(
      _closeQuizApp(onSolved: (value) => solvedSucceeded = value),
    );
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-reveal')),
    );
    await tester.pump();

    expect(solvedSucceeded, isFalse);
    expect(
      tester
          .widget<TextField>(
            find.byKey(
              const ValueKey<String>('grammar-article-quiz-close-input'),
            ),
          )
          .controller
          ?.text,
      'La',
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-reveal')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-thumb-up')),
      findsOneWidget,
    );

    final scheme = Theme.of(
      tester.element(find.byType(GrammarArticleQuizPage)),
    ).colorScheme;
    final sentenceFill = tester
        .widget<Material>(
          find.descendant(
            of: find.byType(GrammarArticleQuizPage),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Material &&
                  widget.color ==
                      Color.alphaBlend(
                        Colors.red.withValues(alpha: 0.22),
                        scheme.surfaceContainerHighest,
                      ),
            ),
          ),
        )
        .color;
    expect(sentenceFill, isNotNull);
  });

  testWidgets('close question hint fills one letter and enter stays available',
      (tester) async {
    var solved = false;
    await tester.pumpWidget(
      _closeQuizApp(onSolved: (value) => solved = value),
    );
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-hint')),
    );
    await tester.pump();

    expect(
      tester
          .widget<TextField>(
            find.byKey(
              const ValueKey<String>('grammar-article-quiz-close-input'),
            ),
          )
          .controller
          ?.text,
      'L',
    );
    expect(solved, isFalse);

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-hint')),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-submit')),
    );
    await tester.pump();

    expect(solved, isTrue);
  });

  testWidgets('close question input autofocuses and aligns with sentence text',
      (tester) async {
    await tester.pumpWidget(_closeQuizApp());
    await tester.pump();

    final input = tester.widget<TextField>(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-input')),
    );
    expect(input.focusNode?.hasFocus, isTrue);
    expect(input.autofocus, isTrue);

    final blankBox = tester.getRect(
      find.byKey(const ValueKey<String>('grammar-article-quiz-close-blank')),
    );
    final sentenceBox = tester.getRect(
      find.textContaining('casa è grande.', findRichText: true),
    );
    expect((blankBox.center.dy - sentenceBox.center.dy).abs(), lessThan(3));
    expect(
      tester
          .getSize(
            find.byKey(
                const ValueKey<String>('grammar-article-quiz-close-submit')),
          )
          .height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets(
      'order chips keep identity keys so a middle tap does not reuse another chip',
      (tester) async {
    addTearDown(() {
      GrammarArticleQuizPage.debugRandom = Random.new;
    });
    GrammarArticleQuizPage.debugRandom = _ZeroRandom.new;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GrammarArticleQuizPage(
            question: const GrammarArticleQuizQuestion(
              id: 6,
              chapter: 1,
              type: GrammarArticleQuizType.order,
              kind: GrammarArticleQuizKind.practice,
              prompt: 'Put the words in order.',
              explain: 'Article before noun.',
              tokens: ['uno', 'due', 'tre', 'quattro'],
              correctTokens: ['uno', 'due', 'tre', 'quattro'],
            ),
            alreadySolved: false,
            onSolved: (_) {},
            bottomClearance: 24,
          ),
        ),
      ),
    );
    await tester.pump();

    String bankKey(int id) => 'grammar-article-quiz-order-bank-$id';
    String builtKey(int id) => 'grammar-article-quiz-order-built-$id';

    expect(find.byKey(ValueKey<String>(bankKey(0))), findsOneWidget);
    expect(find.byKey(ValueKey<String>(bankKey(1))), findsOneWidget);
    expect(find.byKey(ValueKey<String>(bankKey(2))), findsOneWidget);
    expect(find.byKey(ValueKey<String>(bankKey(3))), findsOneWidget);

    await tester.tap(find.byKey(ValueKey<String>(bankKey(2))));
    await tester.pump();

    expect(find.byKey(ValueKey<String>(bankKey(2))), findsNothing);
    expect(find.byKey(ValueKey<String>(builtKey(2))), findsOneWidget);
    expect(find.byKey(ValueKey<String>(bankKey(0))), findsOneWidget);
    expect(find.byKey(ValueKey<String>(bankKey(1))), findsOneWidget);
    expect(find.byKey(ValueKey<String>(bankKey(3))), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(ValueKey<String>(builtKey(2))),
        matching: find.text('quattro', findRichText: true),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'match question selects gold, grades green or red, either column first',
      (tester) async {
    var solved = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GrammarArticleQuizPage(
            question: const GrammarArticleQuizQuestion(
              id: 5,
              chapter: 1,
              type: GrammarArticleQuizType.match,
              kind: GrammarArticleQuizKind.practice,
              prompt: 'Match the articles.',
              explain: 'Gender agrees.',
              pairs: [
                GrammarArticleQuizPair(left: 'il', right: 'masculine'),
                GrammarArticleQuizPair(left: 'la', right: 'feminine'),
              ],
            ),
            alreadySolved: false,
            onSolved: (value) => solved = value,
            bottomClearance: 24,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scheme = Theme.of(
      tester.element(find.byType(GrammarArticleQuizPage)),
    ).colorScheme;
    const gold = Color.fromARGB(255, 223, 175, 17);
    const correctTint = Color(0xFF5F9F74);
    final selectedFill = Color.alphaBlend(
      gold.withValues(alpha: 0.48),
      scheme.surfaceContainerHighest,
    );
    final correctFill = Color.alphaBlend(
      correctTint.withValues(alpha: 0.22),
      scheme.surfaceContainerHighest,
    );
    final wrongFill = Color.alphaBlend(
      Colors.red.withValues(alpha: 0.22),
      scheme.surfaceContainerHighest,
    );

    Color fillFor(String key) {
      return tester.widget<Material>(find.byKey(ValueKey<String>(key))).color!;
    }

    await tester.tap(
      find.byKey(
          const ValueKey<String>('grammar-article-quiz-match-right-masculine')),
    );
    await tester.pump();
    expect(
      fillFor('grammar-article-quiz-match-right-masculine'),
      selectedFill,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-match-left-la')),
    );
    await tester.pump();
    expect(fillFor('grammar-article-quiz-match-left-la'), wrongFill);
    expect(fillFor('grammar-article-quiz-match-right-masculine'), wrongFill);
    expect(solved, isFalse);

    await tester.tap(
      find.byKey(
          const ValueKey<String>('grammar-article-quiz-match-right-masculine')),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-match-left-il')),
    );
    await tester.pump();
    expect(fillFor('grammar-article-quiz-match-left-il'), correctFill);
    expect(fillFor('grammar-article-quiz-match-right-masculine'), correctFill);

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-match-left-la')),
    );
    await tester.pump();
    expect(fillFor('grammar-article-quiz-match-left-la'), selectedFill);

    await tester.tap(
      find.byKey(
          const ValueKey<String>('grammar-article-quiz-match-right-feminine')),
    );
    await tester.pump();
    expect(fillFor('grammar-article-quiz-match-left-la'), correctFill);
    expect(fillFor('grammar-article-quiz-match-right-feminine'), correctFill);
    expect(solved, isTrue);
  });

  testWidgets(
      'mcq choices are shuffled so the correct answer is not always first',
      (tester) async {
    addTearDown(() {
      GrammarArticleQuizPage.debugRandom = Random.new;
    });
    // Deterministic RNG: Fisher–Yates with nextInt→0 moves the correct "a" off first.
    GrammarArticleQuizPage.debugRandom = _ZeroRandom.new;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GrammarArticleQuizPage(
            question: const GrammarArticleQuizQuestion(
              id: 9,
              chapter: 1,
              type: GrammarArticleQuizType.mcq,
              prompt: 'Pick the right article',
              explain: 'a is correct.',
              choices: [
                GrammarArticleQuizChoice(id: 'a', text: 'correct'),
                GrammarArticleQuizChoice(id: 'b', text: 'wrong-1'),
                GrammarArticleQuizChoice(id: 'c', text: 'wrong-2'),
                GrammarArticleQuizChoice(id: 'd', text: 'wrong-3'),
              ],
              correctId: 'a',
            ),
            alreadySolved: false,
            onSolved: (_) {},
            bottomClearance: 24,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final choiceKeys = tester
        .widgetList<InkWell>(
          find.descendant(
            of: find.byType(GrammarArticleQuizPage),
            matching: find.byType(InkWell),
          ),
        )
        .map((w) => w.key)
        .whereType<ValueKey<String>>()
        .map((k) => k.value)
        .where((k) => k.startsWith('grammar-article-quiz-choice-'))
        .toList();

    expect(choiceKeys, [
      'grammar-article-quiz-choice-b',
      'grammar-article-quiz-choice-c',
      'grammar-article-quiz-choice-d',
      'grammar-article-quiz-choice-a',
    ]);
  });
}

Widget _closeQuizApp({ValueChanged<bool>? onSolved}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: GrammarArticleQuizPage(
        question: const GrammarArticleQuizQuestion(
          id: 4,
          chapter: 1,
          type: GrammarArticleQuizType.close,
          kind: GrammarArticleQuizKind.practice,
          prompt: 'Complete with the correct article.',
          explain: 'Use *la* before feminine nouns.',
          sentence: '___ casa è grande.',
          correctAnswer: 'La',
        ),
        alreadySolved: false,
        onSolved: onSolved ?? (_) {},
        bottomClearance: 24,
      ),
    ),
  );
}

/// [List.shuffle] Fisher–Yates with [nextInt] always 0 rotates the last item forward.
class _ZeroRandom implements Random {
  @override
  int nextInt(int max) => 0;

  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;
}
