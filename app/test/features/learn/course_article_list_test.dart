import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_list_overlay.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

GrammarCatalogFeature _feature({
  required int id,
  required String title,
  bool read = false,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'syntax.item_$id',
    articleTitle: title,
    articleDescription: '$title body',
    cefr: 'A1',
    lemmaCount: 0,
    step: id,
    articleRead: read,
  );
}

void main() {
  testWidgets(
      'lockUpcoming greys later articles and blocks opening them',
      (tester) async {
    final opened = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseArticleList(
            lockUpcoming: true,
            showReadCheck: true,
            features: [
              _feature(id: 1, title: 'Past article', read: true),
              _feature(id: 2, title: 'Current article'),
              _feature(id: 3, title: 'Later article'),
            ],
            onSelect: (feature) => opened.add(feature.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await tester.tap(find.textContaining('Current article').first);
    await tester.pumpAndSettle();
    expect(opened, [2]);
  });

  testWidgets('completed lists stay unlocked when lockUpcoming is on',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseArticleList(
            lockUpcoming: true,
            showReadCheck: true,
            features: [
              _feature(id: 1, title: 'Done one', read: true),
              _feature(id: 2, title: 'Done two', read: true),
            ],
            onSelect: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_rounded), findsNothing);
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(2));
  });
}
