import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_step.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

GrammarCatalogFeature _feature({
  required int id,
  required String cefr,
  bool articleRead = false,
  String name = 'phonology.example',
  String? articleTitle,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: name,
    articleTitle: articleTitle ?? 'Article $id',
    articleDescription: 'Desc $id',
    cefr: cefr,
    lemmaCount: 0,
    step: id,
    articleRead: articleRead,
  );
}

Widget _board({
  required List<CourseCategoryStep> steps,
  required bool locked,
  required bool isCurrentLevel,
  String? currentCategoryKey,
  required ValueChanged<GrammarCatalogFeature> onOpen,
  ValueChanged<CourseCategoryStep>? onOpenPractice,
  ValueChanged<BuildContext>? onLockedTap,
}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SizedBox(
        width: 360,
        height: 640,
        child: CourseGooseBoard(
          steps: steps,
          locked: locked,
          isCurrentLevel: isCurrentLevel,
          currentCategoryKey: currentCategoryKey,
          onOpen: onOpen,
          onOpenPractice: onOpenPractice,
          onLockedTap: onLockedTap,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
      'unlocked step tap lists category articles instead of opening one',
      (tester) async {
    GrammarCatalogFeature? opened;
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(id: 1, cefr: 'A1', name: 'phonology.vowels'),
          _feature(id: 2, cefr: 'A1', name: 'syntax.order'),
          _feature(id: 3, cefr: 'A1', name: 'syntax.questions'),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'phonology',
        onOpen: (feature) => opened = feature,
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(ValueKey(CourseGooseStep.stepKey('phonology'))));
    await tester.pumpAndSettle();

    expect(opened, isNull);
    expect(
        find.byKey(const ValueKey('course-articles-drawer')), findsOneWidget);
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    final sheet = tester.widget<DraggableScrollableSheet>(
      find.byType(DraggableScrollableSheet),
    );
    expect(sheet.initialChildSize, 0.4);
    expect(sheet.maxChildSize, 0.9);
    expect(find.textContaining('Article 1'), findsWidgets);
    expect(find.textContaining('Article 2'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('course-articles-drawer')),
        matching: find.textContaining('Article 1'),
      ),
    );
    await tester.pumpAndSettle();

    expect(opened?.id, 1);
  });

  testWidgets('list overlay shows a fallback title when the article is missing',
      (tester) async {
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(
            id: 1,
            cefr: 'A1',
            name: 'phonology.consonants.palatalization_basics',
            articleTitle: '',
          ),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'phonology',
        onOpen: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(ValueKey(CourseGooseStep.stepKey('phonology'))));
    await tester.pumpAndSettle();

    expect(find.text('Palatalization Basics'), findsWidgets);
  });

  testWidgets('locked step tap does not call onOpen', (tester) async {
    var opened = false;
    var lockedTapped = false;
    final steps = buildCourseCategorySteps([
      _feature(id: 10, cefr: 'A2'),
    ]);

    await tester.pumpWidget(
      _board(
        steps: steps,
        locked: true,
        isCurrentLevel: false,
        onOpen: (_) => opened = true,
        onLockedTap: (_) => lockedTapped = true,
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(ValueKey(CourseGooseStep.stepKey('phonology'))));
    await tester.pump();

    expect(opened, isFalse);
    expect(lockedTapped, isFalse);
    expect(find.byKey(AppSnackbar.inlineBadgeKey), findsOneWidget);
    expect(find.text('Locked'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('later practice steps stay locked until previous steps are done',
      (tester) async {
    var practiceOpened = false;
    final steps = buildCoursePathSteps(
      [
        _feature(id: 1, cefr: 'A1', name: 'phonology.vowels'),
        _feature(id: 2, cefr: 'A1', name: 'orthography.letters'),
        _feature(id: 3, cefr: 'A1', name: 'morphology.words'),
        _feature(id: 4, cefr: 'A1', name: 'syntax.order'),
      ],
      cefr: 'A1',
    );

    await tester.pumpWidget(
      _board(
        steps: steps,
        locked: false,
        isCurrentLevel: false,
        currentCategoryKey: null,
        onOpen: (_) {},
        onOpenPractice: (_) => practiceOpened = true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(ValueKey(CourseGooseStep.stepKey('practice-A1-0'))),
    );
    await tester.pump();

    expect(practiceOpened, isFalse);
    expect(find.byKey(AppSnackbar.inlineBadgeKey), findsOneWidget);
    expect(find.text('Locked'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets(
      'practice is current, not checked, after the preceding articles are read',
      (tester) async {
    final steps = buildCoursePathSteps(
      [
        _feature(
          id: 1,
          cefr: 'A1',
          name: 'phonology.vowels',
          articleRead: true,
        ),
        _feature(
          id: 2,
          cefr: 'A1',
          name: 'orthography.letters',
          articleRead: true,
        ),
        _feature(id: 3, cefr: 'A1', name: 'morphology.words'),
        _feature(id: 4, cefr: 'A1', name: 'syntax.order'),
      ],
      cefr: 'A1',
    );
    expect(steps[2].isPractice, isTrue);
    expect(steps[2].isComplete, isFalse);

    await tester.pumpWidget(
      _board(
        steps: steps,
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'practice-A1-0',
        onOpen: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    expect(find.byKey(const ValueKey('course-continue')), findsOneWidget);
    final continueBox =
        tester.getRect(find.byKey(const ValueKey('course-continue')));
    final practiceBox = tester.getRect(
      find.byKey(ValueKey(CourseGooseStep.stepKey('practice-A1-0'))),
    );
    expect(continueBox.overlaps(practiceBox), isTrue);
  });

  testWidgets('practice step opens after previous article steps are done',
      (tester) async {
    CourseCategoryStep? opened;
    final steps = buildCoursePathSteps(
      [
        _feature(
          id: 1,
          cefr: 'A1',
          name: 'phonology.vowels',
          articleRead: true,
        ),
        _feature(
          id: 2,
          cefr: 'A1',
          name: 'orthography.letters',
          articleRead: true,
        ),
        _feature(id: 3, cefr: 'A1', name: 'morphology.words'),
        _feature(id: 4, cefr: 'A1', name: 'syntax.order'),
      ],
      cefr: 'A1',
    );

    await tester.pumpWidget(
      _board(
        steps: steps,
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'practice-A1-0',
        onOpen: (_) {},
        onOpenPractice: (step) => opened = step,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(ValueKey(CourseGooseStep.stepKey('practice-A1-0'))),
    );
    await tester.pump();

    expect(opened?.categoryKey, 'practice-A1-0');
  });

  testWidgets('later steps than current are locked', (tester) async {
    var opened = false;
    var lockedTapped = false;
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(id: 1, cefr: 'A1', name: 'phonology.vowels'),
          _feature(id: 2, cefr: 'A1', name: 'syntax.order'),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'phonology',
        onOpen: (_) => opened = true,
        onLockedTap: (_) => lockedTapped = true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey('syntax'))));
    await tester.pump();

    expect(opened, isFalse);
    expect(lockedTapped, isFalse);
    expect(find.byKey(AppSnackbar.inlineBadgeKey), findsOneWidget);
    expect(find.text('Locked'), findsOneWidget);
    final stepTop = tester
        .getTopLeft(find.byKey(ValueKey(CourseGooseStep.stepKey('syntax'))))
        .dy;
    final badgeBottom =
        tester.getBottomLeft(find.byKey(AppSnackbar.inlineBadgeKey)).dy;
    expect(badgeBottom, lessThan(stepTop));
    expect(stepTop - badgeBottom, lessThan(24));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('locked step badge follows scroll', (tester) async {
    final scrollController = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListView(
            controller: scrollController,
            children: [
              const SizedBox(height: 240),
              SizedBox(
                width: 360,
                height: 640,
                child: CourseGooseBoard(
                  steps: buildCourseCategorySteps([
                    _feature(id: 1, cefr: 'A1', name: 'phonology.vowels'),
                    _feature(id: 2, cefr: 'A1', name: 'syntax.order'),
                  ]),
                  locked: false,
                  isCurrentLevel: true,
                  currentCategoryKey: 'phonology',
                  onOpen: (_) {},
                ),
              ),
              const SizedBox(height: 800),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey('syntax'))));
    await tester.pump();

    final before =
        tester.getTopLeft(find.byKey(AppSnackbar.inlineBadgeKey));
    scrollController.jumpTo(120);
    await tester.pump();
    final after = tester.getTopLeft(find.byKey(AppSnackbar.inlineBadgeKey));

    expect(after.dy, closeTo(before.dy - 120, 2));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('done step shows a check and current step shows Continue',
      (tester) async {
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(
            id: 1,
            cefr: 'A1',
            name: 'phonology.vowels',
            articleRead: true,
          ),
          _feature(id: 2, cefr: 'A1', name: 'orthography.letters'),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'orthography',
        onOpen: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byKey(const ValueKey('course-continue')), findsOneWidget);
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
    expect(find.text('Article 2'), findsOneWidget);
  });

  testWidgets('labels sit below the step nodes, including the current step',
      (tester) async {
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(
            id: 1,
            cefr: 'A1',
            name: 'phonology.vowels',
            articleRead: true,
          ),
          _feature(id: 2, cefr: 'A1', name: 'orthography.letters'),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'orthography',
        onOpen: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    for (final category in ['phonology', 'orthography']) {
      final node = tester.getRect(
        find.byKey(ValueKey(CourseGooseStep.stepKey(category))),
      );
      final label = tester.getRect(
        find.byKey(ValueKey(CourseGooseStep.labelKey(category))),
      );
      expect(label.top, greaterThan(node.center.dy));
      expect(label.bottom, greaterThan(node.bottom - 2));
      expect((label.center.dx - node.center.dx).abs(), lessThan(24));
    }
  });

  testWidgets('step labels are not ellipsized', (tester) async {
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(id: 1, cefr: 'A1', name: 'discourse.texts'),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'discourse',
        onOpen: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    final text = tester.widget<Text>(find.text('Conversation'));
    expect(text.maxLines, isNull);
    expect(text.overflow, TextOverflow.visible);
    expect(text.softWrap, isFalse);
  });

  testWidgets('Continue sits on the current step, not the next one',
      (tester) async {
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(id: 1, cefr: 'A1', name: 'orthography.letters'),
          _feature(id: 2, cefr: 'A1', name: 'phonology.vowels'),
          _feature(id: 3, cefr: 'A1', name: 'syntax.order'),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'orthography',
        onOpen: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    final continueBox =
        tester.getRect(find.byKey(const ValueKey('course-continue')));
    final currentBox = tester.getRect(
      find.byKey(ValueKey(CourseGooseStep.stepKey('orthography'))),
    );
    final nextBox = tester.getRect(
      find.byKey(ValueKey(CourseGooseStep.stepKey('phonology'))),
    );
    final toCurrentDy = (continueBox.center.dy - currentBox.center.dy).abs();
    final toNextDy = (continueBox.center.dy - nextBox.center.dy).abs();
    expect(continueBox.center.dy, lessThan(nextBox.top));
    expect(toCurrentDy, lessThan(toNextDy));
    expect(toCurrentDy, lessThan(4));
    expect(continueBox.overlaps(currentBox), isTrue);
  });

  testWidgets('Continue height follows the article title', (tester) async {
    Future<double> heightFor(String title) async {
      await tester.pumpWidget(
        _board(
          steps: buildCourseCategorySteps([
            _feature(
              id: 1,
              cefr: 'A1',
              name: 'orthography.letters',
              articleTitle: title,
            ),
          ]),
          locked: false,
          isCurrentLevel: true,
          currentCategoryKey: 'orthography',
          onOpen: (_) {},
        ),
      );
      await tester.pumpAndSettle();
      return tester
          .getRect(find.byKey(const ValueKey('course-continue')))
          .height;
    }

    final shortHeight = await heightFor('Articles');
    final longHeight = await heightFor(
      'A much longer article title that wraps onto a second line',
    );
    expect(shortHeight, lessThan(kCourseGooseCurrentStepSize));
    expect(longHeight, greaterThan(shortHeight + 8));
  });

  testWidgets('Continue opens the next unread article', (tester) async {
    GrammarCatalogFeature? opened;
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(
            id: 1,
            cefr: 'A1',
            name: 'phonology.vowels',
            articleRead: true,
          ),
          _feature(id: 2, cefr: 'A1', name: 'orthography.letters'),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'orthography',
        onOpen: (feature) => opened = feature,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-continue')));
    await tester.pump();

    expect(opened?.id, 2);
  });

  testWidgets('does not show a next-CEFR token', (tester) async {
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(id: 1, cefr: 'B1'),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'phonology',
        onOpen: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('course-level-step')), findsNothing);
    expect(find.text('B2'), findsNothing);
  });

  testWidgets('label tap lists category articles with a check on read ones',
      (tester) async {
    GrammarCatalogFeature? opened;
    await tester.pumpWidget(
      _board(
        steps: buildCourseCategorySteps([
          _feature(
            id: 1,
            cefr: 'A1',
            name: 'phonology.vowels',
            articleRead: true,
          ),
          _feature(id: 2, cefr: 'A1', name: 'orthography.letters'),
        ]),
        locked: false,
        isCurrentLevel: true,
        currentCategoryKey: 'orthography',
        onOpen: (feature) => opened = feature,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(ValueKey(CourseGooseStep.labelKey('phonology'))),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Article 1'), findsWidgets);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await tester.tap(find.textContaining('Article 1').first);
    await tester.pumpAndSettle();

    expect(opened?.id, 1);
  });
}
