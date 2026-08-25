import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_cefr_path_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_step.dart';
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
  testWidgets('tabs switch the selected CEFR when unlocked', (tester) async {
    String? selected;
    final levels = buildCourseCefrLevels([
      _feature(id: 1, cefr: 'A1', articleRead: true),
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
            currentCefr: 'A2',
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
    await tester.pumpAndSettle();

    expect(selected, 'A2');
  });

  testWidgets('locked tap shows a Locked badge and does not switch CEFR',
      (tester) async {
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
            onLockedTap: (cefr, tapContext) {
              AppSnackbar.showNeutralAt(
                tapContext,
                message: 'Locked',
                preferBelow: true,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-tab-A2')));
    await tester.pump();

    expect(selected, isNull);
    expect(find.byKey(AppSnackbar.inlineBadgeKey), findsOneWidget);
    expect(find.text('Locked'), findsOneWidget);
    final tabBottom =
        tester.getBottomLeft(find.byKey(const ValueKey('course-tab-A2'))).dy;
    final badgeTop =
        tester.getTopLeft(find.byKey(AppSnackbar.inlineBadgeKey)).dy;
    expect(badgeTop, greaterThan(tabBottom));
    expect(badgeTop, lessThan(tabBottom + 24));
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
    expect(_pathBackgroundAsset(tester), kCoursePathBackground);
    expect(_pathBackgroundAlignX(tester), coursePathBackgroundAlignX('A1'));

    await pumpSelected('C1');
    await tester.pumpAndSettle();
    expect(_pathBackgroundAsset(tester), kCoursePathBackground);
    expect(_pathBackgroundAlignX(tester), coursePathBackgroundAlignX('C1'));
  });

  testWidgets('locked level has no lock icon on its tab', (tester) async {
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

    expect(find.byIcon(Icons.lock_rounded), findsNothing);
  });

  testWidgets('swiping the path selects the next unlocked CEFR',
      (tester) async {
    String? selected;
    final levels = buildCourseCefrLevels([
      _feature(id: 1, cefr: 'A1', articleRead: true),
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
            currentCefr: 'A2',
            onSelectedCefr: (cefr) => selected = cefr,
            onOpenFeature: (_) {},
            onLockedTap: (_, __) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.fling(
      find.byKey(const ValueKey('course-path-pages')),
      const Offset(-400, 0),
      1000,
    );
    await tester.pumpAndSettle();

    expect(selected, 'A2');
  });

  testWidgets('dragging toward a locked CEFR does not peek it', (tester) async {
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
            onLockedTap: (cefr, tapContext) {
              AppSnackbar.showNeutralAt(
                tapContext,
                message: 'Locked',
                preferBelow: true,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final controller =
        tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(controller.page, closeTo(0, 0.01));

    final pageRect =
        tester.getRect(find.byKey(const ValueKey('course-path-pages')));
    await tester.timedDragFrom(
      Offset(pageRect.centerRight.dx - 24, pageRect.top + 90),
      const Offset(-160, 0),
      const Duration(milliseconds: 280),
    );
    await tester.pump();

    expect(selected, isNull);
    expect(controller.page, closeTo(0, 0.01));
  });

  testWidgets('path card fills the viewport and scrolls internally',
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
            onLearn: () {},
            onPractice: () {},
            onLockedTap: (_, __) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final card = tester.getRect(find.byType(CourseCefrPathCard));
    final background = tester.getRect(find.byType(CourseGoosePathBackground));
    expect(card.height, closeTo(800, 1));
    expect(background.top, closeTo(card.top, 1));
    expect(background.left, closeTo(card.left, 1));
    expect(background.right, closeTo(card.right, 1));
    expect(background.bottom, lessThan(card.bottom));
    expect(
      find.descendant(
        of: find.byType(CourseCefrPathCard),
        matching: find.byType(SingleChildScrollView),
      ),
      findsWidgets,
    );
    expect(find.byKey(const ValueKey('course-learn')), findsOneWidget);
    expect(find.byKey(const ValueKey('course-practice')), findsOneWidget);
    final practiceBottom =
        tester.getBottomLeft(find.byKey(const ValueKey('course-practice'))).dy;
    expect(practiceBottom, closeTo(card.bottom, 16));
  });

  testWidgets(
      'placeholder path shows CEFR tabs, category steps, and scheduled notice',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const notice =
        'This article is scheduled to be written. Come back in a few days.';
    final levels = buildCourseCefrLevels(buildPlaceholderCourseFeatures());

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseCefrPathCard(
            levels: levels,
            selectedCefr: 'A1',
            currentCefr: 'A1',
            tapNotice: notice,
            onSelectedCefr: (_) {},
            onOpenFeature: (_) {},
            onLockedTap: (_, tapContext) {
              AppSnackbar.showNeutralAt(
                tapContext,
                message: notice,
                preferBelow: true,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('course-tab-A1')), findsOneWidget);
    expect(find.byKey(const ValueKey('course-tab-A2')), findsOneWidget);
    expect(find.byKey(const ValueKey('course-tab-C2')), findsOneWidget);
    expect(
      find.byKey(ValueKey(CourseGooseStep.stepKey('phonology'))),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey(CourseGooseStep.stepKey('orthography'))),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey(CourseGooseStep.stepKey('morphology'))),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey(CourseGooseStep.labelKey('phonology'))),
        matching: find.text('Sounds'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey(CourseGooseStep.labelKey('orthography'))),
        matching: find.text('Letters'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey(CourseGooseStep.labelKey('morphology'))),
        matching: find.text('Words'),
      ),
      findsOneWidget,
    );
    expect(find.text('Practice'), findsWidgets);

    await tester
        .tap(find.byKey(ValueKey(CourseGooseStep.stepKey('phonology'))));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(AppSnackbar.inlineBadgeKey), findsOneWidget);
    expect(find.text(notice), findsOneWidget);
    final badge = tester.getRect(find.byKey(AppSnackbar.inlineBadgeKey));
    expect(badge.left, greaterThanOrEqualTo(0));
    expect(badge.right, lessThanOrEqualTo(400));
    expect(badge.top, greaterThanOrEqualTo(0));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Learn starts the next unread article and Practice needs reads',
      (tester) async {
    var learned = 0;
    var practiced = 0;
    final levels = buildCourseCefrLevels([
      _feature(id: 1, cefr: 'A1', articleRead: true),
      _feature(id: 2, cefr: 'A1'),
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
            onLearn: () => learned += 1,
            onPractice: () => practiced += 1,
            onLockedTap: (_, __) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-learn')));
    await tester.pump();
    expect(learned, 1);

    await tester.tap(find.byKey(const ValueKey('course-practice')));
    await tester.pump();
    expect(practiced, 1);
  });

  testWidgets('Learn is disabled when every article is read', (tester) async {
    var learned = 0;
    final levels = buildCourseCefrLevels([
      _feature(id: 1, cefr: 'A1', articleRead: true),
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
            onLearn: () => learned += 1,
            onPractice: () {},
            onLockedTap: (_, __) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final learnButton = tester.widget<ElevatedButton>(
      find.descendant(
        of: find.byKey(const ValueKey('course-learn')),
        matching: find.byType(ElevatedButton),
      ),
    );
    expect(learnButton.onPressed, isNull);
    expect(learned, 0);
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

double _pathBackgroundAlignX(WidgetTester tester) {
  final box = tester.widget<OverflowBox>(
    find.descendant(
      of: find.byType(CourseGoosePathBackground),
      matching: find.byType(OverflowBox),
    ),
  );
  return (box.alignment as Alignment).x;
}
