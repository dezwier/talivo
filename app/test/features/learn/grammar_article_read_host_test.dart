import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_read_host.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('moves reading session when article id changes', (tester) async {
    final calls = <String>[];

    Future<void> start({required int grammarArticleId}) async {
      calls.add('start:$grammarArticleId');
    }

    Future<void> stop({required int grammarArticleId}) async {
      calls.add('stop:$grammarArticleId');
    }

    Widget wrap(int articleId) {
      return MaterialApp(
        home: GrammarArticleReadHost(
          grammarArticleId: articleId,
          readingStart: start,
          readingStop: stop,
          child: Text('article $articleId'),
        ),
      );
    }

    await tester.pumpWidget(wrap(1));
    await tester.pump();

    expect(calls, <String>['start:1']);

    await tester.pumpWidget(wrap(2));
    await tester.pump();

    expect(calls, <String>['start:1', 'stop:1', 'start:2']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(calls, <String>['start:1', 'stop:1', 'start:2', 'stop:2']);
  });
}
