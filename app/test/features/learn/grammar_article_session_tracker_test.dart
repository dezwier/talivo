import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_session_tracker.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class _Call {
  const _Call({required this.id, required this.credit});

  final int id;
  final bool credit;
}

GrammarArticleQuizQuestion _question({int catalogId = 0}) {
  return GrammarArticleQuizQuestion(
    id: 11,
    slug: 'q11',
    chapter: 1,
    type: GrammarArticleQuizType.mcq,
    prompt: 'Which form is feminine?',
    explain: 'la is feminine singular.',
    choices: const [
      GrammarArticleQuizChoice(id: 'a', text: 'il'),
      GrammarArticleQuizChoice(id: 'b', text: 'la'),
    ],
    correctId: 'b',
    grammarCatalogId: catalogId,
  );
}

GrammarCatalogFeature _feature({int id = 7}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'syntax.articles',
    articleTitle: 'Definite articles',
    articleDescription: 'How the article works.',
    cefr: 'A1',
    lemmaCount: 0,
    step: 1,
  );
}

Widget _app(Widget body, {LessonCompletionNotifier? notifier}) {
  final auth = AuthProvider();
  Widget tree = ChangeNotifierProvider<AuthProvider>.value(
    value: auth,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: body),
    ),
  );
  if (notifier != null) {
    tree = ChangeNotifierProvider<LessonCompletionNotifier>.value(
      value: notifier,
      child: tree,
    );
  }
  return tree;
}

void main() {
  tearDown(() {
    GrammarArticleSessionTracker.debugStartReading = null;
    GrammarArticleSessionTracker.debugStopReading = null;
  });

  test('grammarArticleSessionCatalogId prefers article id', () {
    expect(
      grammarArticleSessionCatalogId(
        articleId: 9,
        questions: [_question(catalogId: 4)],
      ),
      9,
    );
  });

  test('grammarArticleSessionCatalogId falls back to first question catalog',
      () {
    expect(
      grammarArticleSessionCatalogId(
        articleId: 0,
        questions: [_question(catalogId: 4), _question(catalogId: 8)],
      ),
      4,
    );
  });

  test('grammarArticleSessionCatalogId is zero without a catalog', () {
    expect(grammarArticleSessionCatalogId(articleId: 0), 0);
  });

  testWidgets('article screen starts then stops a credited reading session',
      (tester) async {
    final starts = <_Call>[];
    final stops = <_Call>[];
    GrammarArticleSessionTracker.debugStartReading =
        ({required grammarArticleId, required creditReadSeconds}) async {
      starts.add(_Call(id: grammarArticleId, credit: creditReadSeconds));
    };
    GrammarArticleSessionTracker.debugStopReading =
        ({required grammarArticleId, required creditReadSeconds}) async {
      stops.add(_Call(id: grammarArticleId, credit: creditReadSeconds));
    };

    await tester.pumpWidget(
      _app(
        GrammarArticleScreen(
          article: GrammarArticle.fromFeature(_feature()),
          feature: _feature(),
          taggedLemmas: const [],
          learningLanguageCode: 'it',
          nativeLanguageCode: 'en',
          onDismiss: () {},
        ),
        notifier: LessonCompletionNotifier(),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(starts, hasLength(1));
    expect(starts.single.id, 7);
    expect(starts.single.credit, isTrue);
    expect(stops, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpAndSettle();

    expect(stops, hasLength(1));
    expect(stops.single.id, 7);
    expect(stops.single.credit, isTrue);
  });

  testWidgets('quiz-only article screen does not credit read seconds',
      (tester) async {
    final starts = <_Call>[];
    GrammarArticleSessionTracker.debugStartReading =
        ({required grammarArticleId, required creditReadSeconds}) async {
      starts.add(_Call(id: grammarArticleId, credit: creditReadSeconds));
    };
    GrammarArticleSessionTracker.debugStopReading =
        ({required grammarArticleId, required creditReadSeconds}) async {};

    await tester.pumpWidget(
      _app(
        GrammarArticleScreen(
          article: GrammarArticle(
            id: 7,
            title: 'Practice',
            description: '',
            text: '',
            quiz: GrammarArticleQuiz(questions: [_question(catalogId: 7)]),
          ),
          feature: _feature(),
          taggedLemmas: const [],
          learningLanguageCode: 'it',
          nativeLanguageCode: 'en',
          paged: true,
          quizOnly: true,
          markReadOnFinish: false,
          onDismiss: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(starts, hasLength(1));
    expect(starts.single.credit, isFalse);
  });

  testWidgets('id-0 course practice uses the first question catalog id',
      (tester) async {
    final starts = <_Call>[];
    GrammarArticleSessionTracker.debugStartReading =
        ({required grammarArticleId, required creditReadSeconds}) async {
      starts.add(_Call(id: grammarArticleId, credit: creditReadSeconds));
    };
    GrammarArticleSessionTracker.debugStopReading =
        ({required grammarArticleId, required creditReadSeconds}) async {};

    await tester.pumpWidget(
      _app(
        GrammarArticleScreen(
          article: GrammarArticle(
            id: 0,
            title: 'Practice',
            description: '',
            text: '',
            quiz: GrammarArticleQuiz(questions: [_question(catalogId: 22)]),
          ),
          feature: _feature(id: 0),
          taggedLemmas: const [],
          learningLanguageCode: 'it',
          nativeLanguageCode: 'en',
          paged: true,
          quizOnly: true,
          markReadOnFinish: false,
          onDismiss: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(starts, hasLength(1));
    expect(starts.single.id, 22);
    expect(starts.single.credit, isFalse);
  });

  testWidgets('nested quiz overlay does not start a second session',
      (tester) async {
    final starts = <_Call>[];
    GrammarArticleSessionTracker.debugStartReading =
        ({required grammarArticleId, required creditReadSeconds}) async {
      starts.add(_Call(id: grammarArticleId, credit: creditReadSeconds));
    };
    GrammarArticleSessionTracker.debugStopReading =
        ({required grammarArticleId, required creditReadSeconds}) async {};

    await tester.pumpWidget(
      _app(
        GrammarArticleScreen(
          article: GrammarArticle.fromFeature(_feature()),
          feature: _feature(),
          taggedLemmas: const [],
          learningLanguageCode: 'it',
          nativeLanguageCode: 'en',
          onDismiss: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(starts, hasLength(1));
    expect(find.byType(GrammarArticleSessionTracker), findsOneWidget);
  });
}
