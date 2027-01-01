import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/language_change_coordinator.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/app_session.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/symbols/data/handwriting_service.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';
import 'package:archipelago/src/features/symbols/presentation/screens/symbols_screen.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_lesson_view.dart';
import 'package:archipelago/src/l10n/generated/app_localizations_en.dart';

import '../../support/account_server.dart';
import '../../support/fake_connectivity.dart';
import '../../support/pump_app.dart';
import '../course/course_fakes.dart' show mockAudioPlayerChannels;
import 'symbol_fixtures.dart';

/// The API of the Symbols: [board] as it stands there; null: no connection.
class _Api implements CourseTransport {
  Map<String, dynamic>? board;
  int boardGets = 0;

  /// While set, every request waits for it.
  Completer<void>? hanging;

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) async {
    boardGets++;
    await hanging?.future;
    return board ?? (throw NetworkException('offline'));
  }

  @override
  Future<dynamic> post(String path, {Object? body}) => throw UnimplementedError();

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();
}

/// `GET /symbols` of a new symbol, a due one and one to practise.
final _board = {
  'learning_language': 'jp',
  'decks': [
    {
      'key': 'h',
      'name': 'Hiragana',
      'groups': [
        {
          'key': 'vowels',
          'kind': 'basic',
          'symbols': [
            {'key': 'h.a', 'symbol': 'あ', 'romanization': 'a', 'in_deck': false, 'leitner_bin': 0},
            {'key': 'h.i', 'symbol': 'い', 'romanization': 'i', 'in_deck': true, 'leitner_bin': 2, 'due': true},
            {'key': 'h.u', 'symbol': 'う', 'romanization': 'u', 'in_deck': true, 'leitner_bin': 2, 'due': false},
          ],
        },
      ],
    },
  ],
};

/// The Symbols hub after a switch from Italian to Japanese made without a connection, with the
/// board of Japanese kept on the device.
void main() {
  final server = AccountServer();
  final originalSend = LessonService.send;
  final l10n = AppLocalizationsEn();
  const reviewKey = ValueKey<String>('learn-hub-review-start');
  const newKey = ValueKey<String>('learn-hub-learn');
  const practiceKey = ValueKey<String>('learn-hub-practice');
  late AuthProvider auth;
  late FakeConnectivity connectivity;
  late _Api api;
  late HandwritingReader realReader;
  late SymbolAudioService realAudio;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await sessionStore.saveToken('token');
    server
      ..reset()
      ..offline = true;
    connectivity = FakeConnectivity()..online = false;
    LessonService.send = (_) async => throw NetworkException('offline');
    mockAudioPlayerChannels();
    realReader = MlKitHandwritingReader.instance;
    realAudio = SymbolAudioService.instance;
    MlKitHandwritingReader.instance = FakeReader(null);
    SymbolAudioService.instance = FakeSymbolAudio();
    auth = AuthProvider();
    api = _Api();
  });
  tearDown(() {
    auth.dispose();
    connectivity.dispose();
    LessonService.send = originalSend;
    MlKitHandwritingReader.instance = realReader;
    SymbolAudioService.instance = realAudio;
  });

  /// The hub in Japanese: switched to just now, or ([waits] false) the pair the API has.
  /// With [sentBefore] the API took the switch in an earlier run of the app, which closed before it
  /// loaded anything; the API is reachable then.
  Future<void> pumpHub(WidgetTester tester, {bool waits = true, bool sentBefore = false}) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
    await ApiResponseCache.instance.set('symbols_board_en_jp', 7, _board);
    auth.debugSetCurrentUserForTest(User.fromJson(AccountServer.userJson(7, learning: waits ? 'it' : 'jp')));
    if (waits) await auth.updateUserLanguages(null, 'jp');
    expect(auth.languageChangeWaiting, waits);
    if (sentBefore) {
      server.offline = false;
      connectivity.online = true;
      await auth.sendLanguageChange();
      expect(auth.languageChangeWaiting, isFalse);
    }
    await pumpLocalizedApp(
      tester,
      LanguageChangeCoordinator(child: SymbolsScreen(service: SymbolsService(transport: api))),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
      ],
      size: const Size(420, 1200),
    );
    await tester.pumpAndSettle();
    api.boardGets = 0;
  }

  final lesson = find.byType(SymbolLessonView);
  final note = find.text(l10n.needsConnection);
  bool isOn(WidgetTester tester, Key key) => tester.widget<InkWell>(find.byKey(key)).onTap != null;

  Future<void> tapAndSettle(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  testWidgets('while a language change waits, New and Review say "needs a connection" and do not start',
      (tester) async {
    await pumpHub(tester);
    expect(note, findsNWidgets(2));
    expect(find.text(l10n.learnHubReviewTitle(1)), findsOneWidget); // the number stays
    for (final key in [reviewKey, newKey]) {
      expect(isOn(tester, key), isFalse);
      await tapAndSettle(tester, key);
      expect(lesson, findsNothing);
    }
    // A start that was on its way.
    final cards = tester.widget<LearnHubSessionCards>(find.byType(LearnHubSessionCards));
    for (final start in [cards.onReview!, cards.onLearn!]) {
      start();
      await tester.pumpAndSettle();
      expect(lesson, findsNothing);
    }
  });

  testWidgets('Practice starts from what is kept', (tester) async {
    await pumpHub(tester);
    await tapAndSettle(tester, practiceKey);
    expect(tester.widget<SymbolLessonView>(lesson).controller.kind, SymbolLessonKind.practice);
  });

  testWidgets('once the change is sent, New and Review are back and the hub loads from the API', (tester) async {
    await pumpHub(tester);
    server.offline = false;
    api.board = _board;
    unawaited(auth.sendLanguageChange()); // the hub is not told of a connection
    await tester.pumpAndSettle();
    expect(auth.languageChangeWaiting, isFalse);
    expect(api.boardGets, 1);
    expect(note, findsNothing);
    expect(isOn(tester, newKey), isTrue);
    await tapAndSettle(tester, reviewKey);
    expect(lesson, findsOneWidget);
  });

  /// The board of the API: `h.a` was learned and `h.i` reviewed on another device, `h.u` fell due.
  Map<String, dynamic> newBoard() {
    final board = jsonDecode(jsonEncode(_board)) as Map<String, dynamic>;
    final symbols = (((board['decks'] as List).single as Map)['groups'] as List).single['symbols'] as List;
    (symbols[0] as Map)
      ..['in_deck'] = true
      ..['leitner_bin'] = 1;
    (symbols[1] as Map)['due'] = false;
    (symbols[2] as Map)['due'] = true;
    symbols.add({'key': 'h.e', 'symbol': 'え', 'romanization': 'e', 'in_deck': false, 'leitner_bin': 0});
    return board;
  }

  Set<String?> asked(WidgetTester tester) => {
        for (final exercise in tester.widget<SymbolLessonView>(lesson).controller.exercises) exercise.symbolTask?.card.key,
      };

  Future<void> leave(WidgetTester tester) async {
    await tester.widget<SymbolLessonView>(lesson).controller.leave(save: false);
    await tester.pumpAndSettle();
  }

  void expectHeld(WidgetTester tester) {
    expect(note, findsNWidgets(2));
    expect(isOn(tester, reviewKey), isFalse);
    expect(isOn(tester, newKey), isFalse);
    tester.widget<LearnHubSessionCards>(find.byType(LearnHubSessionCards)).onReview!();
  }

  for (final sentBefore in [false, true]) {
    testWidgets('after the send New and Review stay off until the board of the API is there (next run: $sentBefore)',
        (tester) async {
      if (sentBefore) api.hanging = Completer<void>();
      await pumpHub(tester, sentBefore: sentBefore);
      api
        ..board = newBoard()
        ..hanging ??= Completer<void>();
      server.offline = false;
      unawaited(auth.sendLanguageChange());
      await tester.pumpAndSettle();
      expectHeld(tester);
      await tester.pumpAndSettle();
      expect(lesson, findsNothing);
      await tapAndSettle(tester, practiceKey);
      expect(lesson, findsOneWidget);
      await leave(tester);

      api.hanging!.complete();
      await tester.pumpAndSettle();
      expect(note, findsNothing);
      await tapAndSettle(tester, reviewKey);
      expect(asked(tester), {'h.u'});
      await leave(tester);
      await tapAndSettle(tester, newKey);
      expect(asked(tester), contains('h.e'));
      expect(asked(tester), isNot(contains('h.a')));
    });
  }

  testWidgets('a board that does not load keeps them off; a pull to refresh gets it', (tester) async {
    await pumpHub(tester);
    server.offline = false;
    unawaited(auth.sendLanguageChange());
    await tester.pumpAndSettle();
    expect(api.boardGets, 1);
    expectHeld(tester);

    api.board = newBoard();
    unawaited(tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh());
    await tester.pumpAndSettle();
    expect(note, findsNothing);
    await tapAndSettle(tester, reviewKey);
    expect(asked(tester), {'h.u'});
  });

  testWidgets('the hub sends the change each time it is shown, and loads once it is sent', (tester) async {
    await pumpHub(tester);
    Future<void> show(bool isCurrentTab) async {
      await pumpLocalizedApp(
        tester,
        LanguageChangeCoordinator(child: SymbolsScreen(service: SymbolsService(transport: api), isCurrentTab: isCurrentTab)),
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
        ],
        size: const Size(420, 1600),
      );
      await tester.pumpAndSettle();
    }

    server
      ..offline = false
      ..languagesStatus = 503;
    server.requests.clear();
    await show(false);
    expect(server.languageRequests, 0);
    await show(true);
    expect(server.languageRequests, 1);
    await tester.pumpWidget(const SizedBox());
    await show(true); // made anew, as at the first look at a subject
    expect(server.languageRequests, 2);
    expect(auth.languageChangeWaiting, isTrue);

    server.languagesStatus = null;
    api.board = newBoard();
    await show(false);
    await show(true);
    expect(auth.languageChangeWaiting, isFalse);
    expect(note, findsNothing);
  });

  testWidgets('a switch made online holds nothing', (tester) async {
    server.offline = false;
    connectivity.online = true;
    await ApiResponseCache.instance.set('symbols_board_en_jp', 7, _board);
    auth.debugSetCurrentUserForTest(User.fromJson(AccountServer.userJson(7)));
    await auth.updateUserLanguages(null, 'jp');
    api.hanging = Completer<void>();
    await pumpHub(tester, waits: false);
    expect(note, findsNothing);
    await tapAndSettle(tester, reviewKey);
    expect(asked(tester), {'h.i'});
  });

  testWidgets('switched away and back without a connection, the pair the API has is not held', (tester) async {
    await ApiResponseCache.instance.set('symbols_board_en_jp', 7, _board);
    auth.debugSetCurrentUserForTest(User.fromJson(AccountServer.userJson(7, learning: 'jp')));
    await auth.updateUserLanguages(null, 'it');
    await auth.updateUserLanguages(null, 'jp');
    expect(auth.languageChangeWaiting, isFalse);
    expect((await const SymbolsService().keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'jp'))!.heldBack,
        isFalse);
  });

  testWidgets('with no change waiting, offline New and Review start from what is kept, as before', (tester) async {
    await pumpHub(tester, waits: false);
    expect(note, findsNothing);
    for (final key in [reviewKey, newKey]) {
      await tapAndSettle(tester, key);
      await tester.widget<SymbolLessonView>(lesson).controller.leave(save: false);
      await tester.pumpAndSettle();
      expect(lesson, findsNothing);
    }
  });
}
