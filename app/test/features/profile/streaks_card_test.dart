import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/streaks_card.dart';
import 'package:archipelago/src/features/shared/domain/streaks.dart';
import '../../support/pump_app.dart';

String _text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey<String>(key))).data!;

void main() {
  test('streaks read from the API, and from one that knows none', () {
    final streaks = Streaks.fromJson({
      'answer_streak': 4,
      'answer_streak_best': 31,
      'day_streak': 6,
      'day_streak_best': 12,
      'day_streak_minutes': 10,
      'practiced_today': true,
      'minutes_today': 14,
    });
    expect((streaks.answerStreak, streaks.answerStreakBest), (4, 31));
    expect((streaks.dayStreak, streaks.dayStreakBest, streaks.practicedToday), (6, 12, true));
    expect(Streaks.fromJson(const {}).dayStreakMinutes, 10);
  });

  testWidgets('the card shows the day streak and the run of right answers, each with its longest',
      (tester) async {
    await tester.pumpWidget(localizedApp(StreaksCard(
      userId: 1,
      load: () async => const Streaks(
          answerStreak: 4, answerStreakBest: 31, dayStreak: 1, dayStreakBest: 12, practicedToday: true),
    )));
    expect(_text(tester, StreaksCard.dayCurrentKey), '–', reason: 'a dash until the streaks are read');
    await tester.pump();
    expect(_text(tester, StreaksCard.dayCurrentKey), '1 day');
    expect(_text(tester, StreaksCard.dayBestKey), '12 days');
    expect(_text(tester, StreaksCard.answerCurrentKey), '4');
    expect(_text(tester, StreaksCard.answerBestKey), '31');
    expect(find.text('Longest'), findsNWidgets(2));
    expect(find.textContaining('minutes'), findsNothing);
  });

  testWidgets('a streak that today has not been added to asks for practice, on the own profile only',
      (tester) async {
    Future<Streaks> load() async => const Streaks(dayStreak: 3, dayStreakBest: 3);
    await tester.pumpWidget(localizedApp(StreaksCard(userId: 1, load: load)));
    await tester.pump();
    expect(find.text('Practice today to keep your streak.'), findsOneWidget);

    await tester.pumpWidget(localizedApp(StreaksCard(userId: 2, public: true, load: load)));
    await tester.pump();
    expect(find.text('Practice today to keep your streak.'), findsNothing);
    expect(_text(tester, StreaksCard.dayCurrentKey), '3 days');
  });

  testWidgets('the streaks are read again when the profile read its statistics again', (tester) async {
    var run = 0;
    Future<Streaks> load() async => Streaks(answerStreak: run, answerStreakBest: run);
    const before = 'stats before the lesson';
    const after = 'stats after the lesson';
    await tester.pumpWidget(localizedApp(StreaksCard(userId: 1, revision: before, load: load)));
    await tester.pump();
    expect(_text(tester, StreaksCard.answerCurrentKey), '0');

    run = 20;
    await tester.pumpWidget(localizedApp(StreaksCard(userId: 1, revision: before, load: load)));
    await tester.pump();
    expect(_text(tester, StreaksCard.answerCurrentKey), '0', reason: 'nothing new was read');

    await tester.pumpWidget(localizedApp(StreaksCard(userId: 1, revision: after, load: load)));
    expect(_text(tester, StreaksCard.answerCurrentKey), '0', reason: 'the old run shows while reading');
    await tester.pump();
    expect(_text(tester, StreaksCard.answerCurrentKey), '20');
    expect(_text(tester, StreaksCard.answerBestKey), '20');
  });

  testWidgets('nothing is shown when the streaks cannot be read', (tester) async {
    await tester.pumpWidget(localizedApp(StreaksCard(userId: 1, load: () async => throw Exception('offline'))));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>(StreaksCard.cardKey)), findsNothing);
  });
}
