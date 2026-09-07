import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_paged_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_route_page.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_session_tracker.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_show.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_top_bar.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

User _testUser({bool isAdmin = false}) {
  return User(
    id: 1,
    username: 'tester',
    email: 'tester@example.com',
    langNative: 'en',
    createdAt: '2026-01-01T00:00:00Z',
    isAdmin: isAdmin,
  );
}

void main() {
  setUp(() {
    GrammarArticleSessionTracker.debugStartReading =
        ({required grammarArticleId, required creditReadSeconds}) async {};
    GrammarArticleSessionTracker.debugStopReading =
        ({required grammarArticleId, required creditReadSeconds}) async {};
  });
  tearDown(() {
    GrammarArticleSessionTracker.debugStartReading = null;
    GrammarArticleSessionTracker.debugStopReading = null;
  });

  testWidgets('article screen shows a close control and the article body',
      (tester) async {
    var dismissed = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: GrammarArticle.fromFeature(feature),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('grammar-article-screen')), findsOneWidget);
    expect(find.byType(CircularHeaderActionButton), findsOneWidget);
    expect(find.text('A1'), findsOneWidget);
    expect(find.text('Syntax'), findsOneWidget);
    expect(find.text('Definite articles'), findsOneWidget);
    expect(find.text('How the article works.'), findsOneWidget);

    await tester.tap(find.byType(CircularHeaderActionButton));
    await tester.pump();
    expect(dismissed, isTrue);
  });

  testWidgets(
      'article sheet header shows level and category instead of the title',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleSheet(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              scrollController: scrollController,
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A1'), findsOneWidget);
    expect(find.text('Syntax'), findsOneWidget);
    expect(find.text('Definite articles'), findsOneWidget);
    expect(find.text('How the article works.'), findsOneWidget);
  });

  testWidgets(
      'left-edge swipe dismisses the article instead of opening the drawer',
      (tester) async {
    var dismissed = false;
    final auth = AuthProvider();
    final lock = ScaffoldDrawerDragLockController();
    addTearDown(auth.dispose);
    addTearDown(lock.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: ScaffoldDrawerDragLockScope(
          controller: lock,
          child: ListenableBuilder(
            listenable: lock,
            builder: (context, _) {
              return MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(
                  drawerEnableOpenDragGesture: lock.dragEnabled,
                  drawer: const Drawer(child: Text('Info drawer')),
                  body: GrammarArticleScreen(
                    article: GrammarArticle.fromFeature(feature),
                    feature: feature,
                    taggedLemmas: const [],
                    learningLanguageCode: 'it',
                    nativeLanguageCode: 'en',
                    onDismiss: () => dismissed = true,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(lock.dragEnabled, isFalse);
    expect(find.text('Info drawer'), findsNothing);

    await tester.dragFrom(const Offset(8, 400), const Offset(280, 0));
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
    expect(find.text('Info drawer'), findsNothing);
  });

  testWidgets(
      'paged article short left-edge drag snaps back without dismissing',
      (tester) async {
    var dismissed = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.timedDragFrom(
      const Offset(8, 400),
      const Offset(80, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();

    expect(dismissed, isFalse);
    expect(find.text('Definite articles'), findsAtLeastNWidgets(1));
  });

  testWidgets(
      'paged article long left-edge drag on intro dismisses to the path',
      (tester) async {
    var dismissed = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.timedDragFrom(
      const Offset(8, 400),
      const Offset(400, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
  });

  testWidgets('paged article intro back button dismisses without marking read',
      (tester) async {
    var dismissed = false;
    var read = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () => dismissed = true,
              onReadChanged: (value) => read = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(const ValueKey('grammar-article-chapter-back')));
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
    expect(read, isFalse);
  });

  testWidgets('paged article left-edge swipe goes back to the previous chapter',
      (tester) async {
    var dismissed = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.\n\n## Usage\n\nUse it with unique nouns.',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(find.text('Forms'), findsOneWidget);

    await tester.timedDragFrom(
      const Offset(8, 400),
      const Offset(400, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();

    expect(dismissed, isFalse);
    expect(find.text('How the article works.'), findsOneWidget);
    expect(find.text('Forms'), findsNothing);
  });

  testWidgets('paged article chapter back-drag does not reveal the path behind',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('path-card-behind'),
                ),
                GrammarArticleScreen(
                  article: article,
                  feature: feature,
                  taggedLemmas: const [],
                  learningLanguageCode: 'it',
                  nativeLanguageCode: 'en',
                  paged: true,
                  onDismiss: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(find.text('Forms'), findsOneWidget);

    final gesture = await tester.startGesture(const Offset(8, 400));
    await gesture.moveBy(const Offset(400, 0));
    await tester.pump();

    expect(find.text('path-card-behind').hitTestable(), findsNothing);

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'paged article short left-edge drag snaps back without changing chapter',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.\n\n## Usage\n\nUse it with unique nouns.',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(find.text('Forms'), findsOneWidget);

    await tester.timedDragFrom(
      const Offset(8, 400),
      const Offset(40, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();

    expect(find.text('Forms'), findsOneWidget);
    expect(find.text('How the article works.'), findsNothing);
  });

  testWidgets(
      'paged article shows Continue then Finish and marks read on Finish',
      (tester) async {
    var dismissed = false;
    var read = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.\n\n## Usage\n\nUse it with unique nouns.',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () => dismissed = true,
              onReadChanged: (value) => read = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('How the article works.'), findsOneWidget);
    expect(find.text('A1'), findsOneWidget);
    expect(find.text('Syntax'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(
      tester.widget<ExerciseNextButton>(find.byType(ExerciseNextButton)).style,
      isNull,
    );
    expect(find.text('Forms'), findsNothing);
    expect(
      find.byKey(const ValueKey('grammar-article-chapter-back')),
      findsOneWidget,
    );

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(find.text('Forms'), findsOneWidget);
    expect(find.text('A1'), findsNothing);
    expect(find.text('A1'), findsNothing);
    expect(find.text('Continue'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('grammar-article-chapter-back')),
      findsOneWidget,
    );

    await tester
        .tap(find.byKey(const ValueKey('grammar-article-chapter-back')));
    await tester.pumpAndSettle();
    expect(find.text('How the article works.'), findsOneWidget);
    expect(find.text('Forms'), findsNothing);
    expect(
      find.byKey(const ValueKey('grammar-article-chapter-back')),
      findsOneWidget,
    );

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(find.text('Forms'), findsOneWidget);

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(find.text('Usage'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);
    expect(
      tester
          .widget<ExerciseNextButton>(find.byType(ExerciseNextButton))
          .style
          ?.backgroundColor
          ?.resolve(const {}),
      kGrammarArticleFavoriteGold,
    );

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(dismissed, isTrue);
    expect(read, isTrue);
  });

  testWidgets('paged unpublished article has no Continue or Finish',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: GrammarArticle.fromFeature(feature),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Continue'), findsNothing);
    expect(find.text('Finish'), findsNothing);
    expect(find.text('How the article works.'), findsOneWidget);
  });

  testWidgets(
      'paged article shows quizzes after chapters and blocks Continue until correct',
      (tester) async {
    var dismissed = false;
    var read = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.',
      quiz: const GrammarArticleQuiz(
        weight: 'light',
        questions: [
          GrammarArticleQuizQuestion(
            id: 101,
            slug: 'c1-01',
            chapter: 1,
            type: GrammarArticleQuizType.mcq,
            prompt: 'Which form is feminine?',
            explain: 'la is feminine singular.',
            choices: [
              GrammarArticleQuizChoice(id: 'a', text: 'il'),
              GrammarArticleQuizChoice(id: 'b', text: 'la'),
              GrammarArticleQuizChoice(id: 'c', text: 'i'),
              GrammarArticleQuizChoice(id: 'd', text: 'gli'),
            ],
            correctId: 'b',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () => dismissed = true,
              onReadChanged: (value) => read = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(find.text('Forms'), findsOneWidget);

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(
      find.text('Which form is feminine?', findRichText: true),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ExerciseNextButton>(find.byType(ExerciseNextButton))
          .onPressed,
      isNull,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-a')),
    );
    await tester.pump();
    expect(
      tester
          .widget<ExerciseNextButton>(find.byType(ExerciseNextButton))
          .onPressed,
      isNull,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-b')),
    );
    await tester.pump();
    expect(find.text('la is feminine singular.', findRichText: true),
        findsOneWidget);
    expect(
      tester
          .widget<ExerciseNextButton>(find.byType(ExerciseNextButton))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(dismissed, isTrue);
    expect(read, isTrue);
  });

  testWidgets(
      'quiz-only practice Finish stays locked until the quiz is solved',
      (tester) async {
    var dismissed = false;
    var read = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 0,
      name: 'practice.review',
      articleTitle: 'Practice',
      articleDescription: '',
      cefr: 'A1',
      lemmaCount: 0,
    );
    final article = GrammarArticle(
      id: 0,
      title: 'Practice',
      description: '',
      text: '',
      quiz: const GrammarArticleQuiz(
        weight: 'light',
        questions: [
          GrammarArticleQuizQuestion(
            id: 201,
            slug: 'practice-01',
            chapter: 1,
            type: GrammarArticleQuizType.mcq,
            kind: GrammarArticleQuizKind.practice,
            prompt: 'Which form is feminine?',
            explain: 'la is feminine singular.',
            choices: [
              GrammarArticleQuizChoice(id: 'a', text: 'il'),
              GrammarArticleQuizChoice(id: 'b', text: 'la'),
              GrammarArticleQuizChoice(id: 'c', text: 'i'),
              GrammarArticleQuizChoice(id: 'd', text: 'gli'),
            ],
            correctId: 'b',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              quizOnly: true,
              quizSampleCount: 1,
              markReadOnFinish: false,
              onDismiss: () => dismissed = true,
              onReadChanged: (value) => read = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Finish'), findsOneWidget);
    expect(
      tester
          .widget<ExerciseNextButton>(find.byType(ExerciseNextButton))
          .onPressed,
      isNull,
    );
    expect(read, isFalse);

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-b')),
    );
    await tester.pump();
    expect(
      tester
          .widget<ExerciseNextButton>(find.byType(ExerciseNextButton))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(dismissed, isTrue);
    expect(read, isTrue);
  });

  testWidgets('second quiz question starts unsolved and Continue stays locked',
      (tester) async {
    var dismissed = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.',
      quiz: const GrammarArticleQuiz(
        weight: 'light',
        questions: [
          GrammarArticleQuizQuestion(
            id: 101,
            slug: 'c1-01',
            chapter: 1,
            type: GrammarArticleQuizType.mcq,
            prompt: 'Which form is feminine?',
            explain: 'la is feminine singular.',
            choices: [
              GrammarArticleQuizChoice(id: 'a', text: 'il'),
              GrammarArticleQuizChoice(id: 'b', text: 'la'),
              GrammarArticleQuizChoice(id: 'c', text: 'i'),
              GrammarArticleQuizChoice(id: 'd', text: 'gli'),
            ],
            correctId: 'b',
          ),
          GrammarArticleQuizQuestion(
            id: 102,
            slug: 'c1-02',
            chapter: 1,
            type: GrammarArticleQuizType.mcq,
            prompt: 'Which form is masculine plural?',
            explain: 'i is masculine plural.',
            choices: [
              GrammarArticleQuizChoice(id: 'a', text: 'il'),
              GrammarArticleQuizChoice(id: 'b', text: 'la'),
              GrammarArticleQuizChoice(id: 'c', text: 'i'),
              GrammarArticleQuizChoice(id: 'd', text: 'gli'),
            ],
            correctId: 'c',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(
      find.text('Which form is feminine?', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-b')),
    );
    await tester.pump();
    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();

    expect(
      find.text('Which form is masculine plural?', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.text('i is masculine plural.', findRichText: true),
      findsNothing,
    );
    expect(
      tester
          .widget<InkWell>(
            find.byKey(const ValueKey<String>('grammar-article-quiz-choice-c')),
          )
          .onTap,
      isNotNull,
    );
    expect(
      tester
          .widget<ExerciseNextButton>(find.byType(ExerciseNextButton))
          .onPressed,
      isNull,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-quiz-choice-c')),
    );
    await tester.pump();
    expect(
      find.text('i is masculine plural.', findRichText: true),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ExerciseNextButton>(find.byType(ExerciseNextButton))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(dismissed, isTrue);
  });

  testWidgets('paged article with weight none has no quiz pages',
      (tester) async {
    var read = false;
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final article = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.',
      quiz: const GrammarArticleQuiz(weight: 'none'),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: article,
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              paged: true,
              onDismiss: () {},
              onReadChanged: (value) => read = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(find.text('Forms'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);

    await tester.tap(find.byType(ExerciseNextButton));
    await tester.pumpAndSettle();
    expect(read, isTrue);
  });

  testWidgets('full article drawer shows Practice when the article has a body',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleSheet(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              scrollController: scrollController,
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('grammar-article-practice')),
      findsOneWidget,
    );
    expect(find.text('Practice'), findsOneWidget);
  });

  testWidgets('catalog article route is a full screen with the uncut article',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: GrammarArticleRoutePage(
            article: GrammarArticle(
              id: 7,
              title: 'Definite articles',
              description: 'How the article works.',
              text: 'Article body.',
            ),
            feature: feature,
            taggedLemmas: const [],
            isLoadingTaggedLemmas: false,
            learningLanguageCode: 'it',
            nativeLanguageCode: 'en',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(GrammarArticleSheet), findsNothing);
    expect(find.byType(GrammarArticleScreen), findsOneWidget);
    expect(find.text('Article body.'), findsOneWidget);
    expect(find.text('How the article works.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('grammar-article-practice')),
      findsOneWidget,
    );
    expect(find.text('Continue'), findsNothing);
  });

  testWidgets('Practice is hidden when the article has no body',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleSheet(
              article: GrammarArticle.fromFeature(feature),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              scrollController: scrollController,
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('grammar-article-practice')),
      findsNothing,
    );
  });

  testWidgets('Practice generating stays on the article with a notice',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleSheet(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              scrollController: scrollController,
              onDismiss: () {},
              practiceSessionLoader: (_) async =>
                  const GrammarPracticeSession(status: 'generating'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-practice')),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.text('A new practice session will be ready soon.'),
      findsOneWidget,
    );
    expect(find.byType(GrammarArticlePagedView), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Practice ready opens the quiz-only lesson', (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    const question = GrammarArticleQuizQuestion(
      id: 11,
      slug: 'p1',
      chapter: 1,
      type: GrammarArticleQuizType.mcq,
      kind: GrammarArticleQuizKind.practice,
      prompt: 'Which form is feminine?',
      explain: 'la is feminine singular.',
      choices: [
        GrammarArticleQuizChoice(id: 'a', text: 'il'),
        GrammarArticleQuizChoice(id: 'b', text: 'la'),
        GrammarArticleQuizChoice(id: 'c', text: 'i'),
        GrammarArticleQuizChoice(id: 'd', text: 'gli'),
      ],
      correctId: 'b',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleSheet(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              scrollController: scrollController,
              onDismiss: () {},
              practiceSessionLoader: (_) async => const GrammarPracticeSession(
                status: 'ready',
                questions: [question],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-practice')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GrammarArticlePagedView), findsOneWidget);
    expect(
      find.text('Which form is feminine?', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(GrammarArticleSheet), findsOneWidget);
  });

  testWidgets(
      'Practice from the full article screen overlays the quiz-only lesson',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    const question = GrammarArticleQuizQuestion(
      id: 11,
      slug: 'p1',
      chapter: 1,
      type: GrammarArticleQuizType.mcq,
      kind: GrammarArticleQuizKind.practice,
      prompt: 'Which form is feminine?',
      explain: 'la is feminine singular.',
      choices: [
        GrammarArticleQuizChoice(id: 'a', text: 'il'),
        GrammarArticleQuizChoice(id: 'b', text: 'la'),
        GrammarArticleQuizChoice(id: 'c', text: 'i'),
        GrammarArticleQuizChoice(id: 'd', text: 'gli'),
      ],
      correctId: 'b',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              onDismiss: () {},
              practiceSessionLoader: (_) async => const GrammarPracticeSession(
                status: 'ready',
                questions: [question],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-practice')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GrammarArticlePagedView), findsOneWidget);
    expect(find.byType(GrammarArticleSheet), findsNothing);
    expect(
      find.text('Which form is feminine?', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.byType(CircularHeaderActionButton).last);
    await tester.pumpAndSettle();
    expect(find.byType(GrammarArticlePagedView), findsNothing);
    expect(find.text('Article body.'), findsOneWidget);
  });

  testWidgets('admin full article screen shows regenerate and more-questions',
      (tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_testUser(isAdmin: true));
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('grammar-article-practice')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-admin-regenerate')),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey<String>('grammar-article-admin-more-questions'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('non-admin full article screen hides regenerate and more-questions',
      (tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_testUser());
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('grammar-article-practice')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-admin-regenerate')),
      findsNothing,
    );
    expect(
      find.byKey(
        const ValueKey<String>('grammar-article-admin-more-questions'),
      ),
      findsNothing,
    );
  });

  testWidgets('admin article sheet does not show regenerate or more-questions',
      (tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_testUser(isAdmin: true));
    addTearDown(auth.dispose);
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleSheet(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              scrollController: scrollController,
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('grammar-article-practice')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('grammar-article-admin-regenerate')),
      findsNothing,
    );
    expect(
      find.byKey(
        const ValueKey<String>('grammar-article-admin-more-questions'),
      ),
      findsNothing,
    );
  });

  testWidgets('admin regenerate updates the article body in place',
      (tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_testUser(isAdmin: true));
    addTearDown(auth.dispose);
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              onDismiss: () {},
              articleRegenerator: (_) async => GrammarArticle(
                id: 7,
                title: 'New title',
                description: 'New description.',
                text: 'Rewritten body.',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('grammar-article-admin-regenerate')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rewritten body.'), findsOneWidget);
    expect(find.text('Article body.'), findsNothing);
    expect(find.text('Article updated.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('admin more-questions shows the generating notice',
      (tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_testUser(isAdmin: true));
    addTearDown(auth.dispose);
    var requestedId = 0;
    final feature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GrammarArticleScreen(
              article: GrammarArticle(
                id: 7,
                title: 'Definite articles',
                description: 'How the article works.',
                text: 'Article body.',
              ),
              feature: feature,
              taggedLemmas: const [],
              learningLanguageCode: 'it',
              nativeLanguageCode: 'en',
              onDismiss: () {},
              practiceTopUpLoader: (id) async {
                requestedId = id;
                return const GrammarPracticeSession(status: 'generating');
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        const ValueKey<String>('grammar-article-admin-more-questions'),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(requestedId, 7);
    expect(
      find.text('A new practice session will be ready soon.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 4));
  });
}
