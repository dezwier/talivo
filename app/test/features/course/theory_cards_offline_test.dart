import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/screens/theory_cards_screen.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_deck_tile.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations_en.dart';

import '../../support/fake_connectivity.dart';
import '../../support/pump_app.dart';
import 'course_fakes.dart';
import 'theory_card_fixtures.dart';

void main() {
  final l10n = AppLocalizationsEn();
  final failed = find.byKey(const ValueKey<String>(TheoryCardsScreen.failedKey));
  final tiles = find.byType(TheoryDeckTile);

  late AuthProvider auth;
  late FakeConnectivity connectivity;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CardsView.instance.value = false;
    connectivity = FakeConnectivity();
    auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 7,
        username: 'tester',
        email: 'tester@example.com',
        langNative: 'en',
        langLearning: 'it',
        createdAt: '2026-01-01T00:00:00Z',
      ));
    mockAudioPlayerChannels();
  });
  tearDown(() {
    auth.dispose();
    connectivity.dispose();
  });

  Future<void> pumpScreen(WidgetTester tester, FakeCourseService service, {bool isCurrentTab = true}) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
    await pumpLocalizedApp(
      tester,
      TheoryCardsScreen(service: service, isCurrentTab: isCurrentTab),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
      ],
      size: const Size(390, 1400),
    );
    await tester.pumpAndSettle();
  }

  final board = courseBoard([
    courseStep(1, inDeck: true, bin: 2, title: 'Hello'),
    courseStep(2, inDeck: true, bin: 1, title: 'Alphabet'),
  ]);

  /// No request gets through; with [kept] the board and its cards are on the device.
  FakeCourseService unreachable({bool kept = true}) {
    final service = FakeCourseService()
      ..boardError = NetworkException('offline')
      ..reviewError = NetworkException('offline')
      ..cardError = NetworkException('offline');
    if (kept) {
      service.kept['en-it'] = board;
      for (final id in [1, 2]) {
        service.keptBodies[id] = TheoryCard.fromJson(ruleFirstJson(id: id, title: 'Card $id'));
      }
    }
    return service;
  }

  testWidgets('offline with a kept board: the cards show under the Offline note, and open', (tester) async {
    connectivity.online = false;
    final service = unreachable();
    await pumpScreen(tester, service);
    final note = find.text(l10n.offlineNote);
    expect(note, findsOneWidget);
    expect(tiles, findsNWidgets(2));
    expect(tester.getBottomLeft(note).dy, lessThan(tester.getTopLeft(tiles.first).dy));
    expect(failed, findsNothing);

    await tester.tap(tiles.first);
    await tester.pumpAndSettle();
    expect(find.byType(TheoryFlipCard), findsWidgets);
    await tester.tap(find.byKey(const ValueKey<String>(CardStackView.closeKey)));
    await tester.pumpAndSettle();
    expect(service.reviewCalls, isEmpty);
    expect(service.cardCalls, isEmpty);
  });

  testWidgets('the phone says online but nothing gets through: the kept cards show, without the note', (tester) async {
    await pumpScreen(tester, unreachable());
    expect(tiles, findsNWidgets(2));
    expect(find.text(l10n.offlineNote), findsNothing);
    expect(failed, findsNothing);
  });

  testWidgets('offline with nothing kept: "needs a connection", no Retry', (tester) async {
    connectivity.online = false;
    await pumpScreen(tester, unreachable(kept: false));
    expect(find.text(l10n.offlineNote), findsOneWidget);
    expect(find.descendant(of: failed, matching: find.text(l10n.needsConnection)), findsOneWidget);
    expect(find.text(l10n.courseBoardLoadFailed), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
  });

  testWidgets('when the connection comes back the board loads once, under the card left open; not off the tab',
      (tester) async {
    connectivity.online = false;
    final service = unreachable();
    await pumpScreen(tester, service);
    await tester.tap(tiles.first);
    await tester.pumpAndSettle();
    expect(service.boardCalls, hasLength(1));

    service
      ..boardError = null
      ..boards['en-it'] = board;
    connectivity.online = true;
    await tester.pumpAndSettle();
    expect(service.boardCalls, hasLength(2));
    expect(find.text(l10n.offlineNote), findsNothing);
    expect(find.byType(CardStackView), findsOneWidget);
    connectivity.online = true; // told again, online all along
    await tester.pumpAndSettle();
    expect(service.boardCalls, hasLength(2));

    await pumpScreen(tester, service, isCurrentTab: false);
    connectivity.online = false;
    connectivity.online = true;
    await tester.pumpAndSettle();
    expect(service.boardCalls, hasLength(2));
  });

  testWidgets('online, a failed load still shows Retry', (tester) async {
    final service = unreachable(kept: false);
    await pumpScreen(tester, service);
    expect(find.descendant(of: failed, matching: find.text(l10n.courseBoardLoadFailed)), findsOneWidget);
    expect(find.text(l10n.offlineNote), findsNothing);

    service
      ..boardError = null
      ..boards['en-it'] = board;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();
    expect(failed, findsNothing);
    expect(tiles, findsNWidgets(2));
  });
}
