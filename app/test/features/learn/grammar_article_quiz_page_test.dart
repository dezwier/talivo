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
}
