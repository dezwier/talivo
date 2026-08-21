import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_articles_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_category_labels.dart';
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
  VoidCallback? onLockedTap,
}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: _BoardHost(
        steps: steps,
        locked: locked,
        isCurrentLevel: isCurrentLevel,
        currentCategoryKey: currentCategoryKey,
        onOpen: onOpen,
        onLockedTap: onLockedTap,
      ),
    ),
  );
}

class _BoardHost extends StatefulWidget {
  const _BoardHost({
    required this.steps,
    required this.locked,
    required this.isCurrentLevel,
    this.currentCategoryKey,
    required this.onOpen,
    this.onLockedTap,
  });

  final List<CourseCategoryStep> steps;
  final bool locked;
  final bool isCurrentLevel;
  final String? currentCategoryKey;
  final ValueChanged<GrammarCatalogFeature> onOpen;
  final VoidCallback? onLockedTap;

  @override
  State<_BoardHost> createState() => _BoardHostState();
}

class _BoardHostState extends State<_BoardHost> {
  CourseCategoryStep? _articlesStep;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final articlesStep = _articlesStep;
    return Stack(
      fit: StackFit.expand,
      children: [
        SizedBox(
          width: 360,
          height: 640,
          child: CourseGooseBoard(
            steps: widget.steps,
            locked: widget.locked,
            isCurrentLevel: widget.isCurrentLevel,
            currentCategoryKey: widget.currentCategoryKey,
            onOpen: widget.onOpen,
            onShowArticles: (step) => setState(() => _articlesStep = step),
            onLockedTap: widget.onLockedTap,
          ),
        ),
        if (articlesStep != null)
          CourseArticlesScreen(
            title: courseCategoryAccessibleName(
              l10n,
              articlesStep.categoryKey,
            ),
            categoryKey: articlesStep.categoryKey,
            features: articlesStep.items,
            onSelect: widget.onOpen,
            onDismiss: () => setState(() => _articlesStep = null),
          ),
      ],
    );
  }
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

    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey('syntax'))));
    await tester.pumpAndSettle();

    expect(opened, isNull);
    expect(
        find.byKey(const ValueKey('course-articles-screen')), findsOneWidget);
    expect(find.byType(DraggableScrollableSheet), findsNothing);
    expect(find.byType(CircularHeaderActionButton), findsOneWidget);
    expect(find.textContaining('Article 2'), findsOneWidget);
    expect(find.textContaining('Article 3'), findsOneWidget);

    await tester.tap(find.textContaining('Article 3'));
    await tester.pumpAndSettle();

    expect(opened?.id, 3);
    expect(
        find.byKey(const ValueKey('course-articles-screen')), findsOneWidget);

    await tester.tap(find.byType(CircularHeaderActionButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('course-articles-screen')), findsNothing);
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
        onLockedTap: () => lockedTapped = true,
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(ValueKey(CourseGooseStep.stepKey('phonology'))));
    await tester.pump();

    expect(opened, isFalse);
    expect(lockedTapped, isTrue);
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
    expect(find.text('The sounds'), findsOneWidget);
    expect(find.text('The letters'), findsOneWidget);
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

    final text = tester.widget<Text>(find.text('The conversation'));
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
