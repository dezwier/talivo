import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/screens/symbol_cards_screen.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_board_tile.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_flip_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations_en.dart';

import '../../support/fake_connectivity.dart';
import '../../support/pump_app.dart';
import '../course/course_fakes.dart' show mockAudioPlayerChannels;
import 'symbol_fixtures.dart';

/// The boards of the symbols: the API's ([shown]; null: no connection) and the [kept] one.
class _FakeSymbols extends Fake implements SymbolsService {
  SymbolBoard? shown;
  SymbolBoard? kept;
  int boardCalls = 0;

  @override
  Future<ApiAnswer<SymbolBoard>> board({required String nativeLanguage, required String learningLanguage}) async {
    boardCalls++;
    final value = shown ?? (throw NetworkException('offline'));
    return (value: value, outdated: (_) => false, keep: (_) async {});
  }

  @override
  Future<SymbolBoard?> keptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) async =>
      kept;
}

void main() {
  final l10n = AppLocalizationsEn();
  final failed = find.byKey(const ValueKey<String>(SymbolCardsScreen.failedKey));
  final tiles = find.byType(SymbolBoardTile);

  late AuthProvider auth;
  late FakeConnectivity connectivity;
  late SymbolAudioService realAudio;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SymbolsView.instance.value = SymbolsViewMode.both;
    connectivity = FakeConnectivity();
    auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 7,
        username: 'tester',
        email: 'tester@example.com',
        langNative: 'en',
        langLearning: 'jp',
        createdAt: '2026-01-01T00:00:00Z',
      ));
    mockAudioPlayerChannels();
    realAudio = SymbolAudioService.instance;
    SymbolAudioService.instance = FakeSymbolAudio();
  });
  tearDown(() {
    auth.dispose();
    connectivity.dispose();
    SymbolAudioService.instance = realAudio;
  });

  Future<void> pumpScreen(WidgetTester tester, _FakeSymbols service, {bool isCurrentTab = true}) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
    await pumpLocalizedApp(
      tester,
      SymbolCardsScreen(service: service, isCurrentTab: isCurrentTab),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
      ],
      size: const Size(420, 1200),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('offline with a kept board: the cards show under the Offline note, and open', (tester) async {
    connectivity.online = false;
    await pumpScreen(tester, _FakeSymbols()..kept = board(learned: {'hiragana.a'}));
    final note = find.text(l10n.offlineNote);
    expect(note, findsOneWidget);
    expect(tiles, findsNWidgets(10));
    expect(tester.getBottomLeft(note).dy, lessThan(tester.getTopLeft(find.text('Hiragana')).dy));
    expect(failed, findsNothing);

    await tester.tap(tiles.first);
    await tester.pumpAndSettle();
    expect(find.byType(SymbolFlipCard), findsWidgets);
  });

  testWidgets('the phone says online but nothing gets through: the kept cards show, without the note', (tester) async {
    await pumpScreen(tester, _FakeSymbols()..kept = board());
    expect(tiles, findsNWidgets(10));
    expect(find.text(l10n.offlineNote), findsNothing);
    expect(failed, findsNothing);
  });

  testWidgets('offline with nothing kept: "needs a connection", no Retry', (tester) async {
    connectivity.online = false;
    await pumpScreen(tester, _FakeSymbols());
    expect(find.text(l10n.offlineNote), findsOneWidget);
    expect(find.descendant(of: failed, matching: find.text(l10n.needsConnection)), findsOneWidget);
    expect(find.text(l10n.symbolsLoadFailed), findsNothing);
    expect(find.text(l10n.commonRetry), findsNothing);
  });

  testWidgets('when the connection comes back the board loads once, under the card left open; not off the tab',
      (tester) async {
    connectivity.online = false;
    final service = _FakeSymbols()..kept = board();
    await pumpScreen(tester, service);
    await tester.tap(tiles.first);
    await tester.pumpAndSettle();
    expect(service.boardCalls, 1);

    service.shown = board(learned: {'hiragana.a'});
    connectivity.online = true;
    await tester.pumpAndSettle();
    expect(service.boardCalls, 2);
    expect(find.text(l10n.offlineNote), findsNothing);
    expect(find.byType(CardStackView), findsOneWidget);
    connectivity.online = true; // told again, online all along
    await tester.pumpAndSettle();
    expect(service.boardCalls, 2);

    await pumpScreen(tester, service, isCurrentTab: false);
    connectivity.online = false;
    connectivity.online = true;
    await tester.pumpAndSettle();
    expect(service.boardCalls, 2);
  });

  testWidgets('online, a failed load still shows Retry, in the middle of the screen', (tester) async {
    final service = _FakeSymbols();
    await pumpScreen(tester, service);
    expect(find.descendant(of: failed, matching: find.text(l10n.symbolsLoadFailed)), findsOneWidget);
    expect(find.text(l10n.offlineNote), findsNothing);
    expect(tester.getCenter(failed), const Offset(210, 600));

    service.shown = board();
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();
    expect(failed, findsNothing);
    expect(tiles, findsNWidgets(10));
  });
}
