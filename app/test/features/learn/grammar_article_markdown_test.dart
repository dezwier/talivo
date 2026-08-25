import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';

void main() {
  testWidgets('inline backticks render as a badge, not a code mark',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GrammarArticleMarkdownBody(
            data: 'Use `la` before feminine nouns.',
            selectable: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('grammar-article-code-badge:la')),
      findsOneWidget,
    );
    expect(find.text('la'), findsOneWidget);
    expect(find.textContaining('`la`', findRichText: true), findsNothing);
    expect(find.textContaining('Use', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('before feminine nouns', findRichText: true),
      findsOneWidget,
    );
  });
}
