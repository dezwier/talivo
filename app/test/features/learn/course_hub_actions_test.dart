import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_actions.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('Practice card shows the intro greeting like Talks',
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
            now: DateTime(2026, 9, 1, 15),
            languageNameOverride: 'Italian',
            languageCodeOverride: 'it',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(CourseHubActions));
    final l10n = AppLocalizations.of(context)!;
    expect(find.text(l10n.courseNextLesson), findsNothing);
    expect(find.text(l10n.coursePracticeSmallPrint), findsNothing);
    expect(find.text(l10n.cardsGreetingAfternoon), findsOneWidget);
    expect(find.text('Keep your Italian moving'), findsOneWidget);
    expect(find.byType(LanguageFlagWidget), findsOneWidget);
    expect(find.byType(HubGreeting), findsOneWidget);
    expect(find.text(l10n.coursePracticeStart), findsOneWidget);
    expect(find.text(l10n.coursePracticeArticleCount(12)), findsOneWidget);

    final greetingTop =
        tester.getTopLeft(find.text(l10n.cardsGreetingAfternoon)).dy;
    final startTop = tester.getTopLeft(find.text(l10n.coursePracticeStart)).dy;
    expect(greetingTop, lessThan(startTop));

    final card = tester.getSize(find.byType(CourseHubActions));
    final screenWidth = tester.getSize(find.byType(MaterialApp)).width;
    expect(card.width, closeTo(screenWidth, 4));

    final chrome = tester.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(CourseHubActions),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect(
      chrome.any((box) {
        final decoration = box.decoration;
        return decoration is BoxDecoration && decoration.border != null;
      }),
      isTrue,
    );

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
