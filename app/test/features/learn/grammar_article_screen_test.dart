import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_screen.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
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
    expect(find.text('Definite articles'), findsAtLeastNWidgets(1));
    expect(find.text('How the article works.'), findsOneWidget);

    await tester.tap(find.byType(CircularHeaderActionButton));
    await tester.pump();
    expect(dismissed, isTrue);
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
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Forms'), findsNothing);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Forms'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Usage'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);

    await tester.tap(find.text('Finish'));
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
      'paged view resplits when a later article replaces an in-flight one',
      (tester) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final firstFeature = GrammarCatalogFeature(
      id: 7,
      name: 'syntax.articles',
      articleTitle: 'Definite articles',
      articleDescription: 'How the article works.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 1,
    );
    final secondFeature = GrammarCatalogFeature(
      id: 8,
      name: 'syntax.pronouns',
      articleTitle: 'Pronouns',
      articleDescription: 'How pronouns work.',
      cefr: 'A1',
      lemmaCount: 0,
      step: 2,
    );
    final firstArticle = GrammarArticle(
      id: 7,
      title: 'Definite articles',
      description: 'How the article works.',
      text: '## Forms\n\nLe and la.',
    );
    final secondArticle = GrammarArticle(
      id: 8,
      title: 'Pronouns',
      description: 'How pronouns work.',
      text: '## Subject\n\nIo and tu.',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: _SwappablePagedArticle(
              article: firstArticle,
              feature: firstFeature,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Forms'), findsOneWidget);

    final hostState = tester.state<_SwappablePagedArticleState>(
      find.byType(_SwappablePagedArticle),
    );
    hostState.show(secondArticle, secondFeature);
    await tester.pumpAndSettle();

    expect(find.text('Pronouns'), findsAtLeastNWidgets(1));
    expect(find.text('How pronouns work.'), findsOneWidget);
    expect(find.text('Forms'), findsNothing);
    expect(find.text('Subject'), findsNothing);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Subject'), findsOneWidget);
    expect(find.text('Forms'), findsNothing);
  });
}

class _SwappablePagedArticle extends StatefulWidget {
  const _SwappablePagedArticle({
    required this.article,
    required this.feature,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature feature;

  @override
  State<_SwappablePagedArticle> createState() => _SwappablePagedArticleState();
}

class _SwappablePagedArticleState extends State<_SwappablePagedArticle> {
  late GrammarArticle _article = widget.article;
  late GrammarCatalogFeature _feature = widget.feature;

  void show(GrammarArticle article, GrammarCatalogFeature feature) {
    setState(() {
      _article = article;
      _feature = feature;
    });
  }

  @override
  Widget build(BuildContext context) {
    return GrammarArticleScreen(
      article: _article,
      feature: _feature,
      taggedLemmas: const [],
      learningLanguageCode: 'it',
      nativeLanguageCode: 'en',
      paged: true,
      onDismiss: () {},
    );
  }
}
