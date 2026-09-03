import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_actions.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('Practice card shows title, ready count, and start action',
      (tester) async {
    var practiced = 0;
    var filtered = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseHubActions(
            articleCount: 12,
            onPractice: () => practiced += 1,
            onFilter: () => filtered += 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(CourseHubActions));
    final l10n = AppLocalizations.of(context)!;
    expect(find.text(l10n.coursePracticeWhatYouKnow), findsOneWidget);
    expect(find.text(l10n.coursePracticeReadyCount(12)), findsOneWidget);
    expect(find.text(l10n.coursePracticeStart), findsOneWidget);
    expect(find.byIcon(Icons.shuffle_rounded), findsOneWidget);
    expect(find.text(l10n.cardsGreetingAfternoon), findsNothing);

    final card = tester.getSize(find.byType(CourseHubActions));
    final screenWidth = tester.getSize(find.byType(MaterialApp)).width;
    expect(card.width, closeTo(screenWidth, 4));

    await tester.tap(find.byKey(const ValueKey('course-practice')));
    expect(practiced, 1);
    expect(filtered, 0);
  });

  testWidgets('Filter icon does not start practice', (tester) async {
    var practiced = 0;
    var filtered = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseHubActions(
            articleCount: 3,
            onPractice: () => practiced += 1,
            onFilter: () => filtered += 1,
            filterActive: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-practice-filter')));
    expect(filtered, 1);
    expect(practiced, 0);
  });

  testWidgets('Practice is disabled when onPractice is null', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: CourseHubActions(
            articleCount: 0,
            onPractice: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final inkWell = tester.widget<InkWell>(
      find.byKey(const ValueKey('course-practice')),
    );
    expect(inkWell.onTap, isNull);
  });
}
