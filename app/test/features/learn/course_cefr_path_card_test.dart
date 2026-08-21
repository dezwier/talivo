import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_cefr_path_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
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
            onLockedTap: (_, __) {},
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

  testWidgets('locked tap shows a neutral badge at the tap', (tester) async {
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
            onLockedTap: (cefr, tapContext) {
              AppSnackbar.showNeutralAt(
                tapContext,
                message: 'Finish A1 to unlock A2',
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-tab-A2')));
    await tester.pump();

    expect(find.byKey(AppSnackbar.inlineBadgeKey), findsOneWidget);
    expect(find.text('Finish A1 to unlock A2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('selected CEFR chooses that level path background',
      (tester) async {
    final levels = buildCourseCefrLevels([
      _feature(id: 1, cefr: 'A1'),
      _feature(id: 2, cefr: 'C1'),
    ]);

    Future<void> pumpSelected(String cefr) {
      return tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CourseCefrPathCard(
              levels: levels,
              selectedCefr: cefr,
              currentCefr: 'A1',
              onSelectedCefr: (_) {},
              onOpenFeature: (_) {},
              onLockedTap: (_, __) {},
            ),
          ),
        ),
      );
    }

    await pumpSelected('A1');
    await tester.pumpAndSettle();
    expect(_pathBackgroundAsset(tester), kCoursePathBackgroundA1);

    await pumpSelected('C1');
    await tester.pumpAndSettle();
    expect(_pathBackgroundAsset(tester), coursePathBackgroundAsset('C1'));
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
            onLockedTap: (_, __) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
  });

  testWidgets('path card sizes to the path and does not scroll internally',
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
          body: ListView(
            children: [
              CourseCefrPathCard(
                levels: levels,
                selectedCefr: 'A1',
                currentCefr: 'A1',
                onSelectedCefr: (_) {},
                onOpenFeature: (_) {},
                onLockedTap: (_, __) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final card = tester.getRect(find.byType(CourseCefrPathCard));
    final background = tester.getRect(find.byType(CourseGoosePathBackground));
    expect(card.height, lessThan(800));
    expect(background.top, closeTo(card.top, 1));
    expect(background.left, closeTo(card.left, 1));
    expect(background.right, closeTo(card.right, 1));
    expect(background.bottom, closeTo(card.bottom, 1));
    expect(
      find.descendant(
        of: find.byType(CourseCefrPathCard),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
  });
}

String _pathBackgroundAsset(WidgetTester tester) {
  final image = tester.widget<Image>(
    find.descendant(
      of: find.byType(CourseGoosePathBackground),
      matching: find.byType(Image),
    ),
  );
  return (image.image as AssetImage).assetName;
}
