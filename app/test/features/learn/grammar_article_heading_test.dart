import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_heading.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets(
      'unpublished article shows title, description, and scheduled notice',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GrammarArticleHeading(
            title: 'Articles',
            description: 'How articles work in Italian.',
            hasBody: false,
          ),
        ),
      ),
    );

    expect(find.text('Articles'), findsOneWidget);
    expect(find.text('How articles work in Italian.'), findsOneWidget);
    expect(
      find.text(
        'This article is scheduled to be written. Come back in a few days.',
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.schedule_outlined), findsOneWidget);
  });

  testWidgets('unpublished article without a title still shows description',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GrammarArticleHeading(
            title: '',
            description: 'YAML native blurb about this feature.',
            hasBody: false,
          ),
        ),
      ),
    );

    expect(find.text('YAML native blurb about this feature.'), findsOneWidget);
    expect(
      find.text(
        'This article is scheduled to be written. Come back in a few days.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('written article does not show the scheduled notice',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: GrammarArticleHeading(
            title: 'Articles',
            description: 'How articles work in Italian.',
            hasBody: true,
          ),
        ),
      ),
    );

    expect(
      find.text(
        'This article is scheduled to be written. Come back in a few days.',
      ),
      findsNothing,
    );
  });

  test('displayTitle falls back to a readable YAML name', () {
    final feature = GrammarCatalogFeature(
      id: 9,
      name: 'phonology.consonants.palatalization_basics',
      articleTitle: '',
      articleDescription: 'YAML native blurb',
      cefr: 'A1',
      lemmaCount: 0,
    );
    expect(feature.displayTitle, 'Palatalization Basics');
    final article = GrammarArticle.fromFeature(feature);
    expect(article.title, 'Palatalization Basics');
    expect(article.description, 'YAML native blurb');
    expect(article.hasBody, isFalse);
  });

  test('fromFeature keeps catalog title and description with empty body', () {
    final feature = GrammarCatalogFeature(
      id: 9,
      name: 'morphology.articles',
      articleTitle: 'Articles',
      articleDescription: 'YAML native blurb',
      cefr: 'A1',
      lemmaCount: 0,
    );
    final article = GrammarArticle.fromFeature(feature);
    expect(article.hasBody, isFalse);
    expect(article.title, 'Articles');
    expect(article.description, 'YAML native blurb');
  });
}
