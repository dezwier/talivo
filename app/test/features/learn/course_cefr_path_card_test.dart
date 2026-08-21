import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_cefr_path_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

GrammarCatalogFeature _feature({
  required int id,
  required String cefr,
  bool articleRead = false,
  String name = 'phonology.example',
}) {
  return GrammarCatalogFeature(
    id: id,
    name: name,
    articleTitle: 'Article $id',
    articleDescription: 'Desc $id',
    cefr: cefr,
    lemmaCount: 0,
    step: id,
    articleRead: articleRead,
  );
}

void main() {
  testWidgets('tabs switch the selected CEFR', (tester) async {
    String? selected;
    final levels = buildCourseCefrLevels([
      _feature(id: 1, cefr: 'A1'),
      _feature(id: 2, cefr: 'A2'),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseCefrPathCard(
            levels: levels,
            selectedCefr: 'A1',
            currentCefr: 'A1',
            onSelectedCefr: (cefr) => selected = cefr,
            onOpenFeature: (_) {},
            onShowArticles: (_) {},
            onLockedTap: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('course-tab-A1')), findsOneWidget);
    expect(find.byKey(const ValueKey('course-tab-A2')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('course-tab-A2')));
    await tester.pump();

    expect(selected, 'A2');
  });

  testWidgets('locked level shows a lock on its tab', (tester) async {
    final levels = buildCourseCefrLevels([
      _feature(id: 1, cefr: 'A1'),
      _feature(id: 2, cefr: 'A2'),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseCefrPathCard(
            levels: levels,
            selectedCefr: 'A1',
            currentCefr: 'A1',
            onSelectedCefr: (_) {},
            onOpenFeature: (_) {},
            onShowArticles: (_) {},
            onLockedTap: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
  });

  testWidgets('path card fills the viewport and fades the path edges',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final levels = buildCourseCefrLevels([
      _feature(id: 1, cefr: 'A1'),
      _feature(id: 2, cefr: 'A2'),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseCefrPathCard(
            levels: levels,
            selectedCefr: 'A1',
            currentCefr: 'A1',
            onSelectedCefr: (_) {},
            onOpenFeature: (_) {},
            onShowArticles: (_) {},
            onLockedTap: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final card = tester.getSize(find.byType(CourseCefrPathCard));
    expect(card.height, closeTo(800, 1));
    expect(find.byType(ShaderMask), findsWidgets);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
  });
}
