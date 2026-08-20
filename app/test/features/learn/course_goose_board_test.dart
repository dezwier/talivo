import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

GrammarCatalogFeature _feature({
  required int id,
  required String cefr,
  bool articleRead = false,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'phonology.example',
    articleTitle: 'Article $id',
    articleDescription: 'Desc $id',
    cefr: cefr,
    lemmaCount: 0,
    step: id,
    articleRead: articleRead,
  );
}

void main() {
  testWidgets('unlocked step tap calls onOpen', (tester) async {
    GrammarCatalogFeature? opened;
    final features = [
      _feature(id: 1, cefr: 'A1'),
      _feature(id: 2, cefr: 'A1'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseGooseBoard(
            features: features,
            locked: false,
            isCurrentLevel: true,
            currentFeatureId: 1,
            onOpen: (feature) => opened = feature,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-step-1')));
    await tester.pump();

    expect(opened?.id, 1);
  });

  testWidgets('locked step tap does not call onOpen', (tester) async {
    var opened = false;
    var lockedTapped = false;
    final features = [
      _feature(id: 10, cefr: 'A2'),
      _feature(id: 11, cefr: 'A2'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseGooseBoard(
            features: features,
            locked: true,
            isCurrentLevel: false,
            onOpen: (_) => opened = true,
            onLockedTap: () => lockedTapped = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-step-10')));
    await tester.pump();

    expect(opened, isFalse);
    expect(lockedTapped, isTrue);
  });

  testWidgets('read step keeps its number and has no check icon',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseGooseBoard(
            features: [
              _feature(id: 1, cefr: 'A1', articleRead: true),
              _feature(id: 2, cefr: 'A1'),
              _feature(id: 3, cefr: 'A1'),
            ],
            locked: false,
            isCurrentLevel: true,
            currentFeatureId: 2,
            nextCefr: 'A2',
            onOpen: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
  });

  testWidgets('center step shows the next CEFR level', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseGooseBoard(
            features: [
              _feature(id: 1, cefr: 'B1'),
              _feature(id: 2, cefr: 'B1'),
            ],
            locked: false,
            isCurrentLevel: true,
            currentFeatureId: 1,
            nextCefr: 'B2',
            onOpen: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('course-level-step')), findsOneWidget);
    expect(find.text('B2'), findsOneWidget);
    expect(find.text('B1'), findsNothing);
  });

  testWidgets('locked center step tap does not open an article',
      (tester) async {
    var opened = false;
    var lockedTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseGooseBoard(
            features: [
              _feature(id: 10, cefr: 'A2'),
              _feature(id: 11, cefr: 'A2'),
            ],
            locked: true,
            isCurrentLevel: false,
            nextCefr: 'B1',
            onOpen: (_) => opened = true,
            onNextLevelLockedTap: () => lockedTapped = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-level-step')));
    await tester.pump();

    expect(opened, isFalse);
    expect(lockedTapped, isTrue);
  });
}
