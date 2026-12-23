import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/membership/data/free_pack_service.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/free_pack_builder.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/pack_finished_sheet.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_next_line.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/pump_app.dart';

User _user({bool subscriber = false}) => User(
      id: 7,
      username: 'tester',
      email: 'tester@example.com',
      langNative: 'en',
      langLearning: 'it',
      isSubscriber: subscriber,
      createdAt: '2026-01-01T00:00:00Z',
    );

Map<String, Object?> _progress(int started) => {
      'pack': 'A1.1',
      'next_pack': 'A1.2',
      'started_count': started,
      'card_count': 100,
    };

void main() {
  late AuthProvider auth;
  late int asked;
  Object? answer;
  final fetch = FreePackService.fetch;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    asked = 0;
    answer = _progress(100);
    FreePackService.fetch = (native, learning) async {
      asked++;
      return answer;
    };
  });
  tearDown(() {
    auth.dispose();
    FreePackService.fetch = fetch;
  });

  Future<void> pump(WidgetTester tester, {required int newCount, bool refreshing = false}) async {
    await pumpLocalizedApp(
      tester,
      SingleChildScrollView(
        child: FreePackBuilder(
          newCount: newCount,
          refreshing: refreshing,
          builder: (context, pack, onUnlock) => LearnHubSessionCards(
            unlock: pack == null
                ? null
                : (title: '${pack.pack} finished!', subtitle: '${pack.next} · Premium', action: 'Unlock ${pack.next}', onPressed: onUnlock),
            dueCount: 0,
            newAvailableCount: newCount,
            practiceEligibleCount: 2,
            masteredFraction: 0.25,
            started: true,
            canStart: true,
            countsRefreshing: false,
            startingScenario: null,
            onReview: () {},
            onLearn: () {},
            onPractice: () {},
          ),
        ),
      ),
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
      size: const Size(420, 1200),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('after the last new card: the message once, then Unlock on the hub', (tester) async {
    await pump(tester, newCount: 4);
    expect(asked, 1);
    await pump(tester, newCount: 4, refreshing: true);
    await pump(tester, newCount: 0);
    expect(find.byType(PackFinishedSheet), findsOneWidget);
    expect(find.descendant(of: find.byType(PackFinishedSheet), matching: find.text('A1.1 finished!')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(PackFinishedSheet.laterKey)));
    await tester.pumpAndSettle();
    expect(find.byType(PremiumComparisonDrawer), findsNothing);
    expect(find.text('Unlock A1.2'), findsOneWidget);

    await pump(tester, newCount: 0, refreshing: true);
    await pump(tester, newCount: 0);
    expect(find.byType(PackFinishedSheet), findsNothing, reason: 'told once');

    await tester.tap(find.text('Unlock A1.2'));
    await tester.pumpAndSettle();
    expect(find.byType(PremiumComparisonDrawer), findsOneWidget);
  });

  testWidgets('the unlock button of the message opens Premium', (tester) async {
    await pump(tester, newCount: 4, refreshing: true);
    await pump(tester, newCount: 0);
    await tester.tap(find.byKey(const ValueKey(PackFinishedSheet.unlockKey)));
    await tester.pumpAndSettle();
    expect(find.byType(PremiumComparisonDrawer), findsOneWidget);
  });

  testWidgets('out of new cards with the pack not finished (filters): nothing', (tester) async {
    answer = _progress(50);
    await pump(tester, newCount: 0);
    expect(asked, 1);
    expect(find.textContaining('Unlock'), findsNothing);
  });

  testWidgets('from 70% of the pack: what comes next, in a line that opens Premium', (tester) async {
    answer = _progress(69);
    await pump(tester, newCount: 31);
    expect(find.byKey(const ValueKey(PremiumNextLine.lineKey)), findsNothing);
    answer = _progress(72);
    await pump(tester, newCount: 31, refreshing: true);
    await pump(tester, newCount: 28);
    expect(find.text('72 of 100 in A1.1 · next: A1.2 with Premium'), findsOneWidget);
    expect(find.byType(PackFinishedSheet), findsNothing);
    await tester.tap(find.byKey(const ValueKey(PremiumNextLine.lineKey)));
    await tester.pumpAndSettle();
    expect(find.byType(PremiumComparisonDrawer), findsOneWidget);
  });

  testWidgets('Premium is never asked nor told', (tester) async {
    auth.debugSetCurrentUserForTest(_user(subscriber: true));
    await pump(tester, newCount: 0, refreshing: true);
    await pump(tester, newCount: 0);
    expect(asked, 0);
    expect(find.byType(PackFinishedSheet), findsNothing);
  });
}
