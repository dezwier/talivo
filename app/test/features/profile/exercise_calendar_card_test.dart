import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );
  }

  testWidgets('tapping active day shows learning minutes', (tester) async {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final dateIso = '${yesterday.year.toString().padLeft(4, '0')}-'
        '${yesterday.month.toString().padLeft(2, '0')}-'
        '${yesterday.day.toString().padLeft(2, '0')}';

    final practiceDaily = PracticeDaily(
      languageData: [
        LanguagePracticeData(
          languageCode: 'en',
          dailyData: [
            PracticeDailyData(date: dateIso, count: 42),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      wrap(
        ExerciseCalendarCard(
          userId: 1,
          dailyGoal: 10,
          showDailyGoalSelector: false,
          practiceDaily: practiceDaily,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dayFinder =
        find.byKey(ValueKey<String>('exercise-calendar-day-$dateIso'));
    expect(dayFinder, findsOneWidget);

    await tester.tap(dayFinder);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('exercise-calendar-tooltip')),
        findsOneWidget);
    expect(find.textContaining('42'), findsOneWidget);
  });

  testWidgets('day tooltip stays inside a narrow viewport', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1.0;

    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final dateIso = '${yesterday.year.toString().padLeft(4, '0')}-'
        '${yesterday.month.toString().padLeft(2, '0')}-'
        '${yesterday.day.toString().padLeft(2, '0')}';

    final practiceDaily = PracticeDaily(
      languageData: [
        LanguagePracticeData(
          languageCode: 'en',
          dailyData: [
            PracticeDailyData(date: dateIso, count: 42),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      wrap(
        ExerciseCalendarCard(
          userId: 1,
          dailyGoal: 10,
          showDailyGoalSelector: false,
          practiceDaily: practiceDaily,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(ValueKey<String>('exercise-calendar-day-$dateIso')),
    );
    await tester.pump();

    final tooltip = tester.getRect(
      find.byKey(const ValueKey<String>('exercise-calendar-tooltip')),
    );
    expect(tooltip.left, greaterThanOrEqualTo(0));
    expect(tooltip.top, greaterThanOrEqualTo(0));
    expect(tooltip.right, lessThanOrEqualTo(400.5));
    expect(tooltip.bottom, lessThanOrEqualTo(700.5));
  });

  testWidgets('day fill opacity scales with daily goal ratio', (tester) async {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final dateIso = '${yesterday.year.toString().padLeft(4, '0')}-'
        '${yesterday.month.toString().padLeft(2, '0')}-'
        '${yesterday.day.toString().padLeft(2, '0')}';

    final practiceDaily = PracticeDaily(
      languageData: [
        LanguagePracticeData(
          languageCode: 'en',
          dailyData: [
            PracticeDailyData(date: dateIso, count: 15),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      wrap(
        ExerciseCalendarCard(
          userId: 1,
          dailyGoal: 30,
          showDailyGoalSelector: false,
          practiceDaily: practiceDaily,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dayFinder =
        find.byKey(ValueKey<String>('exercise-calendar-day-$dateIso'));
    expect(dayFinder, findsOneWidget);

    final dayContainerFinder =
        find.descendant(of: dayFinder, matching: find.byType(Container)).first;
    final dayContainer = tester.widget<Container>(dayContainerFinder);
    final decoration = dayContainer.decoration! as BoxDecoration;

    expect(decoration.color, isNotNull);
    expect(decoration.color!.a, closeTo(0.5, 0.01));
  });

  testWidgets('day fill opacity is capped at 100 percent', (tester) async {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final dateIso = '${yesterday.year.toString().padLeft(4, '0')}-'
        '${yesterday.month.toString().padLeft(2, '0')}-'
        '${yesterday.day.toString().padLeft(2, '0')}';

    final practiceDaily = PracticeDaily(
      languageData: [
        LanguagePracticeData(
          languageCode: 'en',
          dailyData: [
            PracticeDailyData(date: dateIso, count: 120),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      wrap(
        ExerciseCalendarCard(
          userId: 1,
          dailyGoal: 30,
          showDailyGoalSelector: false,
          practiceDaily: practiceDaily,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dayFinder =
        find.byKey(ValueKey<String>('exercise-calendar-day-$dateIso'));
    expect(dayFinder, findsOneWidget);

    final dayContainerFinder =
        find.descendant(of: dayFinder, matching: find.byType(Container)).first;
    final dayContainer = tester.widget<Container>(dayContainerFinder);
    final decoration = dayContainer.decoration! as BoxDecoration;

    expect(decoration.color, isNotNull);
    expect(decoration.color!.a, closeTo(1.0, 0.01));
  });
}
