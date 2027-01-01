import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:lfd_sounds/lfd_sounds.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_sheet.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/symbols/data/handwriting_service.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/screens/symbol_cards_screen.dart';
import 'package:archipelago/src/features/symbols/presentation/screens/symbols_screen.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/drawing_pad.dart';
import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/common_widgets/floating_round_button.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_widgets.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_card_art.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_filter_sheet.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_flip_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_draw_exercise_widget.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_lesson_view.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_match_exercise_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations_en.dart';

import '../../support/fake_connectivity.dart';
import '../../support/pump_app.dart';
import '../course/course_fakes.dart' show mockAudioPlayerChannels;
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_board_tile.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_tile.dart';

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

/// `GET /symbols` of two symbols: `h.a`, new unless [learned], and `h.i`, in the deck and due unless
/// [reviewed].
Map<String, dynamic> _boardJson({bool learned = false, bool reviewed = false}) => {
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
                {'key': 'h.a', 'symbol': 'あ', 'romanization': 'a', 'in_deck': learned, 'leitner_bin': learned ? 1 : 0},
                {'key': 'h.i', 'symbol': 'い', 'romanization': 'i', 'in_deck': true, 'leitner_bin': 2, 'due': !reviewed},
              ],
            },
          ],
        },
      ],
    };

class _FakeSymbols implements SymbolsService {
  _FakeSymbols(this.shown);

  SymbolBoard shown;
  int boardCalls = 0;

  @override
  Future<ApiAnswer<SymbolBoard>> board({required String nativeLanguage, required String learningLanguage}) async {
    boardCalls++;
    return (value: shown, outdated: (_) => false, keep: (_) async {});
  }

  @override
  Future<SymbolBoard?> keptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) async =>
      null;

  @override
  Future<void> patchKeptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
    Set<String> learned = const {},
    Set<String> reviewed = const {},
  }) async {}

  @override
  Future<bool> hasSymbols({required String learningLanguage}) async => true;

  @override
  Future<String> audioUrl({required String learningLanguage, required String key}) async => 'clip';
}

void main() {
  late AuthProvider auth;
  late FakeConnectivity connectivity;
  late List<PendingLesson> sent;
  late SymbolAudioService realAudio;
  late FakeSymbolAudio audio;
  late HandwritingReader realReader;
  final originalSend = LessonService.send;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SymbolsView.instance.value = SymbolsViewMode.both;
    LessonOutboxStore.debugReset();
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
    sent = [];
    LessonService.send = (lesson) async => sent.add(lesson);
    AnswerSounds.debugOnPlay = (_) {};
    mockAudioPlayerChannels();
    realAudio = SymbolAudioService.instance;
    realReader = MlKitHandwritingReader.instance;
    MlKitHandwritingReader.instance = FakeReader(null);
    SymbolAudioService.instance = audio = FakeSymbolAudio();
  });

  tearDown(() {
    auth.dispose();
    connectivity.dispose();
    LessonService.send = originalSend;
    AnswerSounds.debugOnPlay = null;
    SymbolAudioService.instance = realAudio;
    MlKitHandwritingReader.instance = realReader;
  });

  Finder byKey(String key) => find.byKey(ValueKey<String>(key));

  Future<void> pump(WidgetTester tester, Widget screen) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
    await pumpLocalizedApp(
      tester,
      screen,
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
      ],
      size: const Size(420, 1200),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the filter, turns [deck] off, and closes it.
  Future<void> filterOut(WidgetTester tester, String deck) async {
    await tester.tap(byKey(SymbolsScreen.filterKey));
    await tester.pumpAndSettle();
    await tester.tap(byKey(SymbolFilterSheet.deckKey(deck)));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
  }

  testWidgets('the decks are picked in the filter, not on the hub: all on until it says otherwise', (tester) async {
    await pump(tester, SymbolsScreen(service: _FakeSymbols(board())));
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Hiragana'), findsOneWidget, reason: 'New names the deck it learns from');
    await tester.tap(byKey(SymbolsScreen.filterKey));
    await tester.pumpAndSettle();
    FilterSheetChip chip(String deck) => tester.widget<FilterSheetChip>(byKey(SymbolFilterSheet.deckKey(deck)));
    expect(chip('hiragana').isSelected, isTrue);
    expect(chip('katakana').isSelected, isTrue);
    await tester.tap(byKey(SymbolFilterSheet.deckKey('hiragana')));
    await tester.pumpAndSettle();
    expect(chip('hiragana').isSelected, isFalse);
    // The last deck on stays on.
    await tester.tap(byKey(SymbolFilterSheet.deckKey('katakana')));
    await tester.pumpAndSettle();
    expect(chip('katakana').isSelected, isTrue);
  });

  testWidgets('the Cards grid has the filter too: a deck off leaves the grid, the button shows a dot; Random shuffles a deck into one grid', (tester) async {
    await pump(tester, SymbolCardsScreen(service: _FakeSymbols(board())));
    List<String> shown() => [for (final t in tester.widgetList<SymbolBoardTile>(find.byType(SymbolBoardTile))) t.card.key];
    final dot = find.descendant(
      of: find.byKey(SymbolCardsScreen.filterButtonKey),
      matching: find.byKey(FloatingRoundButton.badgeKey),
    );
    final course = shown();
    expect(course.where((key) => key.startsWith('katakana.')), isNotEmpty);
    expect(dot, findsNothing);
    expect(find.byKey(const ValueKey<String>(SymbolsScreen.filterKey)), findsNothing);

    await tester.tap(find.byKey(SymbolCardsScreen.filterButtonKey));
    await tester.pumpAndSettle();
    FilterSheetChip chip(String key) => tester.widget<FilterSheetChip>(byKey(key));
    expect(chip(SymbolFilterSheet.sortKey(SymbolsSort.course)).isSelected, isTrue);
    await tester.tap(byKey(SymbolFilterSheet.deckKey('katakana')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(shown(), course.where((key) => key.startsWith('hiragana.')).toList());
    expect(find.text('Katakana'), findsNothing);
    expect(dot, findsOneWidget);

    // Random: the same symbols, in one grid (no row of its own for the k row).
    await tester.tap(find.byKey(SymbolCardsScreen.filterButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(byKey(SymbolFilterSheet.sortKey(SymbolsSort.random)));
    await tester.pumpAndSettle();
    expect(chip(SymbolFilterSheet.sortKey(SymbolsSort.random)).isSelected, isTrue);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(shown().toSet(), course.where((key) => key.startsWith('hiragana.')).toSet());
    final tiles = tester.widgetList<SymbolBoardTile>(find.byType(SymbolBoardTile)).toList();
    final tops = {for (final tile in tiles) tester.getTopLeft(find.byWidget(tile)).dy};
    final columns = SymbolBoardTile.columnsFor(board());
    expect(tops.length, (tiles.length / columns).ceil(), reason: 'full rows, however the symbols were taught');
  });

  testWidgets('the lessons\' filter has no sort, and shows a dot on its button with a deck off', (tester) async {
    await pump(tester, SymbolsScreen(service: _FakeSymbols(board())));
    final dot = find.descendant(of: byKey(SymbolsScreen.filterKey), matching: find.byType(FilterDot));
    expect(dot, findsNothing);
    await tester.tap(byKey(SymbolsScreen.filterKey));
    await tester.pumpAndSettle();
    expect(byKey(SymbolFilterSheet.sortKey(SymbolsSort.random)), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await filterOut(tester, 'hiragana');
    expect(dot, findsOneWidget);
  });

  testWidgets('a New lesson of the picked deck, start to report: its answers go out once', (tester) async {
    final service = _FakeSymbols(board());
    // The reader reads every drawing as ア, ウ or イ: right for each katakana drawn.
    final reader = FakeReader(['ア', 'イ', 'ウ']);
    MlKitHandwritingReader.instance = reader;
    await pump(tester, SymbolsScreen(service: service));
    await filterOut(tester, 'hiragana');
    await tester.tap(byKey('learn-hub-learn-start'));
    await tester.pumpAndSettle();
    expect(byKey(SymbolsScreen.lessonKey), findsOneWidget);

    Future<void> next() async {
      await tester.tap(find.text('Next').hitTestable().first);
      await tester.pumpAndSettle();
    }

    // Three discoveries and the summary.
    for (var i = 0; i < 4; i++) {
      await next();
    }
    // Six matches: pick the asked symbol.
    for (var i = 0; i < 6; i++) {
      final match = tester.widget<SymbolMatchExerciseWidget>(find.byType(SymbolMatchExerciseWidget));
      await tester.tap(byKey(SymbolMatchExerciseWidget.optionKey(match.exercise.symbolTask!.card.key)));
      await tester.pumpAndSettle();
      await next();
    }
    // Three traces (skipped: a fail) and three drawings (read right).
    for (var i = 0; i < 6; i++) {
      expect(find.byType(SymbolDrawExerciseWidget), findsOneWidget);
      if (i < 3) {
        await tester.tap(byKey(SymbolDrawExerciseWidget.skipKey));
      } else {
        final pad = byKey(DrawingPad.padKey);
        final gesture = await tester.startGesture(tester.getCenter(pad));
        await gesture.moveBy(const Offset(30, 30));
        await gesture.moveBy(const Offset(30, 30));
        await gesture.up();
        await tester.pump();
        await tester.tap(byKey(SymbolDrawExerciseWidget.checkKey));
      }
      await tester.pumpAndSettle();
      await next();
    }
    expect(find.byType(LessonReportCardWidget), findsOneWidget);
    expect(find.byType(ExerciseCarouselWidget), findsNothing);
    // Its symbols are the Symbols grid's tiles, as large as there.
    final reported = find.descendant(of: find.byType(LessonReportCardWidget), matching: find.byType(SymbolBoardTile));
    expect(reported, findsWidgets);
    final cell = tester.getSize(reported.first);
    expect(cell.height, SymbolBoardTile.heightFor(420 - 32, 5));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(sent, hasLength(1));
    final lesson = sent.single;
    expect(lesson.kind, 'new');
    final answers = lesson.symbolExercises;
    expect(answers, hasLength(15), reason: '3 symbols: discovery, two matches, trace, draw');
    expect({for (final a in answers) a['symbol_key']}, {'katakana.a', 'katakana.i', 'katakana.u'});
    expect(answers.where((a) => a['exercise_type'] == 'symbol_trace').every((a) => a['result'] == 'fail'), isTrue);
    expect(answers.where((a) => a['exercise_type'] == 'symbol_draw').every((a) => a['result'] == 'success'), isTrue);
  });

  group('what the next lessons need is fetched ahead', () {
    late FakeReader reader;
    setUp(() => MlKitHandwritingReader.instance = reader = FakeReader(const []));

    testWidgets('once for each board of the API\'s, whatever else the hub shows', (tester) async {
      final service = _FakeSymbols(board(learned: {'hiragana.a', 'hiragana.i'}, due: {'hiragana.i'}));
      await pump(tester, SymbolsScreen(service: service));
      final fetched = audio.ahead.single;
      expect(fetched.language, 'jp');
      expect(fetched.keys, [
        'hiragana.u', 'hiragana.e', 'hiragana.o', 'hiragana.ka', 'hiragana.ki', //
        'katakana.a', 'katakana.i', 'katakana.u', 'hiragana.i', 'hiragana.a',
      ]);
      expect(reader.prepared, ['jp']);
      await tester.tap(byKey(SymbolsScreen.filterKey));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(audio.ahead, hasLength(1), reason: 'the filter was opened, the pick is the same');

      service.shown = board(learned: {'hiragana.a'});
      await pump(tester, SymbolsScreen(service: service, isCurrentTab: false));
      await pump(tester, SymbolsScreen(service: service));
      expect(audio.ahead, hasLength(2));
      expect(reader.prepared, ['jp', 'jp']);

      expect(fetched.wanted!(), isTrue);
      auth.debugSetCurrentUserForTest(null);
      await tester.pumpAndSettle();
      expect(fetched.wanted!(), isFalse, reason: 'signed out');
    });

    testWidgets('once more for another pick of decks: its next symbols, not the model again', (tester) async {
      await pump(tester, SymbolsScreen(service: _FakeSymbols(board())));
      await filterOut(tester, 'hiragana');
      expect(audio.ahead, hasLength(2));
      expect(audio.ahead.last.keys, ['katakana.a', 'katakana.i', 'katakana.u']);
      expect(reader.prepared, ['jp']);
      // The last deck on stays on: the same pick.
      await filterOut(tester, 'katakana');
      expect(audio.ahead, hasLength(2));
    });

    testWidgets('not for a kept board', (tester) async {
      await ApiResponseCache.instance.set('symbols_board_en_jp', 7, _boardJson());
      await pump(tester, SymbolsScreen(service: SymbolsService(transport: _Api())));
      expect(find.byType(LearnHubSessionCards), findsOneWidget);
      expect(audio.ahead, isEmpty);
      expect(reader.prepared, isEmpty);
    });

    testWidgets('a board that comes during a lesson waits for its end', (tester) async {
      final service = _FakeSymbols(board());
      await pump(tester, SymbolsScreen(service: service));
      tester.widget<LearnHubSessionCards>(find.byType(LearnHubSessionCards)).onLearn!();
      await tester.pumpAndSettle();
      service.shown = board(learned: {'hiragana.a'});
      await pump(tester, SymbolsScreen(service: service, isCurrentTab: false));
      await pump(tester, SymbolsScreen(service: service));
      expect(service.boardCalls, 2);
      expect(audio.ahead, hasLength(1));

      await tester.widget<SymbolLessonView>(find.byType(SymbolLessonView)).controller.leave(save: false);
      await tester.pumpAndSettle();
      expect(audio.ahead, hasLength(2));
    });

    testWidgets('no handwriting model where every symbol is traced', (tester) async {
      const traced = SymbolCard(key: 'e.a', symbol: 'ـا', romanization: 'a', traceOnly: true);
      await pump(
        tester,
        SymbolsScreen(
          service: _FakeSymbols(const SymbolBoard(learningLanguage: 'ar', decks: [
            SymbolDeck(key: 'e', name: 'End', groups: [SymbolGroup(key: 'g', kind: 'basic', symbols: [traced])]),
          ])),
        ),
      );
      expect(audio.ahead, hasLength(1));
      expect(reader.prepared, isEmpty);
    });
  });

  group('the kept board follows a lesson', () {
    /// What today's lessons are made of: how many are new, due, and to practise.
    (int, int, int) offered(WidgetTester tester) {
      final cards = tester.widget<LearnHubSessionCards>(find.byType(LearnHubSessionCards));
      return (cards.newAvailableCount, cards.dueCount, cards.practiceEligibleCount);
    }

    Future<void> letItRecord(WidgetTester tester) async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
    }

    /// Starts a lesson, answers all of it on its controller, and goes through its report.
    Future<void> doLesson(WidgetTester tester, void Function() start) async {
      start();
      await tester.pumpAndSettle();
      final view = tester.widget<SymbolLessonView>(find.byType(SymbolLessonView));
      for (final exercise in view.controller.exercises) {
        view.controller.completeExerciseTracking(exercise, ExerciseOutcome.succeeded);
      }
      view.onFinish();
      await letItRecord(tester);
      view.onReportDone();
      await letItRecord(tester);
      expect(byKey(SymbolsScreen.lessonKey), findsNothing);
    }

    void learn(WidgetTester tester) => tester.widget<LearnHubSessionCards>(find.byType(LearnHubSessionCards)).onLearn!();
    void review(WidgetTester tester) =>
        tester.widget<LearnHubSessionCards>(find.byType(LearnHubSessionCards)).onReview!();

    testWidgets('without a connection: its symbols are not offered again, nor after a restart', (tester) async {
      LessonService.send = (_) async => throw NetworkException('offline');
      await ApiResponseCache.instance.set('symbols_board_en_jp', 7, _boardJson());
      final service = SymbolsService(transport: _Api());
      await pump(tester, SymbolsScreen(service: service));
      expect(offered(tester), (1, 1, 0));
      await doLesson(tester, () => learn(tester));
      expect(offered(tester), (0, 1, 1));
      await doLesson(tester, () => review(tester));
      expect(offered(tester), (0, 0, 2));

      await tester.pumpWidget(const SizedBox());
      await pump(tester, SymbolsScreen(service: service));
      expect(offered(tester), (0, 0, 2));
      expect(await LessonOutboxStore.pending(), hasLength(2));
    });

    testWidgets('online, the board is not fetched while the API refuses the lesson; once taken, it is, once',
        (tester) async {
      LessonService.send = (_) async => throw ServerException('no', 500);
      final api = _Api()..board = _boardJson();
      final service = SymbolsService(transport: api);
      Future<void> awayAndBack() async {
        await pump(tester, SymbolsScreen(service: service, isCurrentTab: false));
        await pump(tester, SymbolsScreen(service: service));
      }

      await pump(tester, SymbolsScreen(service: service));
      await doLesson(tester, () => learn(tester));
      await awayAndBack();
      expect(offered(tester), (0, 1, 1));
      expect(api.boardGets, 1);

      LessonService.send = (lesson) async => sent.add(lesson);
      api.board = _boardJson(learned: true);
      await awayAndBack();
      expect(sent, hasLength(1));
      expect(api.boardGets, 2);

      api.board = _boardJson(learned: true, reviewed: true);
      await doLesson(tester, () => review(tester));
      expect(sent, hasLength(2));
      expect(api.boardGets, 3);
      expect(offered(tester), (0, 0, 2));
    });

    final l10n = AppLocalizationsEn();
    final failed = byKey(SymbolsScreen.failedKey);

    /// For a hub that pulses, which never settles.
    Future<void> pumpFrames(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    testWidgets('offline: the note shows, and New, Review and Practice start', (tester) async {
      connectivity.online = false;
      LessonService.send = (_) async => throw NetworkException('offline');
      await ApiResponseCache.instance.set('symbols_board_en_jp', 7, _boardJson());
      await pump(tester, SymbolsScreen(service: SymbolsService(transport: _Api())));
      expect(find.text(l10n.offlineNote), findsOneWidget);
      await doLesson(tester, () => learn(tester));
      await doLesson(tester, () => review(tester));
      await doLesson(
          tester, tester.widget<LearnHubSessionCards>(find.byType(LearnHubSessionCards)).onPractice!);
      expect(await LessonOutboxStore.pending(), hasLength(3));
    });

    testWidgets('the connection comes back: the board is fetched once; not during a lesson or off the tab',
        (tester) async {
      connectivity.online = false;
      await ApiResponseCache.instance.set('symbols_board_en_jp', 7, _boardJson());
      final api = _Api();
      final service = SymbolsService(transport: api);
      await pump(tester, SymbolsScreen(service: service));
      expect(api.boardGets, 1);
      api.board = _boardJson(learned: true);
      connectivity.online = true;
      await letItRecord(tester);
      expect(api.boardGets, 2);
      expect(offered(tester), (0, 1, 1));
      expect(find.text(l10n.offlineNote), findsNothing);
      connectivity.online = true; // told again, online all along
      await letItRecord(tester);
      expect(api.boardGets, 2);

      Future<void> offAndOn() async {
        connectivity.online = false;
        await tester.pumpAndSettle();
        connectivity.online = true;
        await letItRecord(tester);
        expect(api.boardGets, 2);
      }

      review(tester);
      await tester.pumpAndSettle();
      await offAndOn();
      await tester.widget<SymbolLessonView>(find.byType(SymbolLessonView)).controller.leave(save: false);
      await pump(tester, SymbolsScreen(service: service, isCurrentTab: false));
      await offAndOn();
    });

    testWidgets('offline with nothing kept: it needs a connection, also while a request hangs; once back it loads',
        (tester) async {
      final api = _Api()..hanging = Completer<void>();
      await pumpLocalizedApp(tester, SymbolsScreen(service: SymbolsService(transport: api)), providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
      ]);
      await pumpFrames(tester);
      final skeleton = byKey(LearnHubLoadingPlaceholder.keyName);
      expect(skeleton, findsOneWidget);
      connectivity.online = false;
      await tester.pump();
      expect(skeleton, findsNothing);
      expect(find.text(l10n.offlineNote), findsOneWidget);
      expect(find.descendant(of: failed, matching: find.text(l10n.needsConnection)), findsOneWidget);
      api.hanging!.complete();
      api.hanging = null;
      await letItRecord(tester);
      expect(find.descendant(of: failed, matching: find.text(l10n.needsConnection)), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsNothing);

      api.board = _boardJson();
      connectivity.online = true;
      await letItRecord(tester);
      expect(failed, findsNothing);
      expect(offered(tester), (1, 1, 0));
    });

    testWidgets('the send of a lesson hangs: the next one starts at once from the board with that lesson in it',
        (tester) async {
      final hanging = Completer<void>();
      LessonService.send = (lesson) async {
        await hanging.future;
        sent.add(lesson);
      };
      final api = _Api()..board = _boardJson();
      await pump(tester, SymbolsScreen(service: SymbolsService(transport: api)));
      learn(tester);
      await tester.pumpAndSettle();
      final first = tester.widget<SymbolLessonView>(find.byType(SymbolLessonView));
      for (final exercise in first.controller.exercises) {
        first.controller.completeExerciseTracking(exercise, ExerciseOutcome.succeeded);
      }
      first.onFinish();
      first.onReportDone();
      await pumpFrames(tester);
      expect(offered(tester), (0, 1, 1));

      review(tester);
      await pumpFrames(tester);
      Set<String> asked() => {
            for (final exercise
                in tester.widget<SymbolLessonView>(find.byType(SymbolLessonView)).controller.exercises)
              exercise.symbolTask!.card.key,
          };
      expect(asked(), {'h.i'});
      expect(sent, isEmpty);
      expect(api.boardGets, 1);

      // The board that comes during the lesson leaves it as it is.
      api.board = _boardJson(learned: true);
      hanging.complete();
      await letItRecord(tester);
      expect(api.boardGets, 2);
      expect(asked(), {'h.i'});
    });
  });

  testWidgets('a bin of the chart opens its symbols as the grid\'s tiles, side by side; a tap opens the symbol',
      (tester) async {
    await pump(tester, SymbolsScreen(service: _FakeSymbols(board())));
    await tester.tap(byKey(LeitnerDistributionCard.binKey(0).value));
    await tester.pumpAndSettle();
    expect(find.byKey(LeitnerBinSheet.sheetKey), findsOneWidget);
    final a = byKey(SymbolsScreen.binCardKey('hiragana.a'));
    final i = byKey(SymbolsScreen.binCardKey('hiragana.i'));
    expect(find.descendant(of: a, matching: find.byType(SymbolTile)), findsOneWidget);
    expect(tester.getTopLeft(i).dy, tester.getTopLeft(a).dy);
    expect(tester.getTopLeft(i).dx, greaterThan(tester.getTopRight(a).dx));
    await tester.tap(a);
    await tester.pumpAndSettle();
    expect(find.byKey(LeitnerBinSheet.sheetKey), findsNothing);
    expect(find.byType(SymbolFlipCard), findsOneWidget);
  });

  testWidgets('the cards screen lists every symbol by deck, and says how many are learned', (tester) async {
    await pump(tester, SymbolCardsScreen(service: _FakeSymbols(board(learned: {'hiragana.a', 'hiragana.i'}))));
    expect(find.text('Hiragana'), findsOneWidget);
    expect(find.text('Katakana'), findsOneWidget);
    expect(find.text('2 of 7 learned'), findsOneWidget);
    expect(byKey(SymbolCardsScreen.tileKey('katakana.u')), findsOneWidget);

    // The tiles of a row fill the width: five across, the first and the last at the edges.
    final first = tester.getRect(byKey(SymbolCardsScreen.tileKey('hiragana.a')));
    final fifth = tester.getRect(byKey(SymbolCardsScreen.tileKey('hiragana.o')));
    expect(first.left, 16);
    expect(fifth.right, 420 - 16);
    expect(fifth.top, first.top);
  });

  testWidgets('every box is as wide, and a learned one takes its card\'s colour, more with every bin', (tester) async {
    await pump(tester, SymbolCardsScreen(service: _FakeSymbols(board(learned: {'hiragana.a'}, bin: 3))));
    Finder tile(String key) => byKey(SymbolCardsScreen.tileKey(key));
    // Hiragana rows of five fill the width; the three katakana are as wide and end before the edge.
    expect(tester.getSize(tile('hiragana.a')).width, tester.getSize(tile('katakana.a')).width);
    expect(tester.getTopRight(tile('katakana.u')).dx, lessThan(tester.getTopRight(tile('hiragana.o')).dx));
    SymbolTile face(String key) =>
        tester.widget<SymbolTile>(find.descendant(of: tile(key), matching: find.byType(SymbolTile)));
    expect(face('hiragana.a').tint, isNotNull);
    expect(face('hiragana.i').tint, isNull); // not learned yet

    SymbolCard card({bool inDeck = true, int bin = 1, bool graduated = false}) =>
        SymbolCard(key: 'k', symbol: 'あ', romanization: 'a', inDeck: inDeck, leitnerBin: bin, graduated: graduated);
    double strength(SymbolCard c) => SymbolCardsScreenState.tintStrength(c, 5);
    expect(strength(card(inDeck: false, bin: 0)), 0);
    expect(strength(card()), lessThan(strength(card(bin: 3))));
    expect(strength(card(bin: 3)), lessThan(strength(card(bin: 4))));
    expect(strength(card(bin: 4)), lessThan(1));
    expect(strength(card(bin: 5, graduated: true)), 1);
  });

  testWidgets('the view button goes round what a tile shows: symbol and sound, the symbol, the sound',
      (tester) async {
    await pump(tester, SymbolCardsScreen(service: _FakeSymbols(board(learned: {'hiragana.a'}))));
    final tile = byKey(SymbolCardsScreen.tileKey('hiragana.a'));
    Finder shown(String text) => find.descendant(of: tile, matching: find.text(text)).hitTestable();
    Future<void> next() async {
      await tester.tap(byKey(CardsViewButton.buttonKey));
      await tester.pumpAndSettle();
    }

    expect(shown('あ'), findsOneWidget);
    expect(shown('a'), findsOneWidget, reason: 'the explanation: both');

    await next();
    expect(shown('あ'), findsOneWidget);
    expect(shown('a'), findsNothing, reason: 'the script alone');

    await next();
    expect(shown('a'), findsOneWidget);
    expect(shown('あ'), findsNothing, reason: 'the sound alone, to recall the symbol from');

    await next();
    expect(shown('あ'), findsOneWidget);
    expect(shown('a'), findsOneWidget);
    expect(find.byType(TurnableCard), findsNothing, reason: 'a tile does not turn');
  });

  testWidgets('every view keeps the symbols in the order they are taught', (tester) async {
    await pump(tester, SymbolCardsScreen(service: _FakeSymbols(board(learned: {'hiragana.a'}))));
    const taught = ['hiragana.a', 'hiragana.i', 'hiragana.u', 'hiragana.e', 'hiragana.o'];
    List<String> shown() => [...taught.reversed]..sort((a, b) {
        final at = tester.getTopLeft(byKey(SymbolCardsScreen.tileKey(a)));
        final bt = tester.getTopLeft(byKey(SymbolCardsScreen.tileKey(b)));
        return at.dy != bt.dy ? at.dy.compareTo(bt.dy) : at.dx.compareTo(bt.dx);
      });
    for (final view in SymbolsViewMode.values) {
      expect(SymbolsView.instance.value, view);
      expect(shown(), taught, reason: view.name);
      await tester.tap(byKey(CardsViewButton.buttonKey));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a tap opens the full cards at that symbol, the next ones under it; they follow the view',
      (tester) async {
    await pump(tester, SymbolCardsScreen(service: _FakeSymbols(board(learned: {'hiragana.a'}))));
    await tester.tap(byKey(SymbolCardsScreen.tileKey('hiragana.i')));
    await tester.pumpAndSettle();
    expect(byKey(CardStackView.viewKey), findsOneWidget);
    final cards = tester.widgetList<SymbolFlipCard>(find.byType(SymbolFlipCard)).toList();
    expect(cards.first.card.key, 'hiragana.i', reason: 'the tapped one at the top');
    expect(cards[1].card.key, 'hiragana.u', reason: 'the next one under it');
    expect(byKey(SymbolFlipCard.sideKey(SymbolCardSide.explanation)), findsWidgets, reason: 'symbol and sound up');
    expect(byKey(SymbolFlipCard.sideKey(SymbolCardSide.immersion)), findsNothing);
    expect(byKey(SymbolCardArt.artKey), findsWidgets, reason: 'its band of art, as a rule card has');

    Future<void> turn() async {
      final card = tester.getRect(byKey(SymbolFlipCard.cardKey).first);
      await tester.tapAt(Offset(card.right - 30, card.top + 40));
      await tester.pumpAndSettle();
    }

    await turn();
    expect(byKey(SymbolFlipCard.sideKey(SymbolCardSide.immersion)), findsOneWidget);
    await turn();
    expect(byKey(SymbolFlipCard.sideKey(SymbolCardSide.immersion)), findsNothing);

    // The one before it is above: scrolled down to.
    await tester.drag(find.byType(SymbolFlipCard).first, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(tester.widgetList<SymbolFlipCard>(find.byType(SymbolFlipCard)).first.card.key, 'hiragana.a');

    // The view button floats over the full cards too: on to the symbol alone, the sound alone, then both.
    await tester.tap(byKey(CardsViewButton.buttonKey).last);
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<SymbolFlipCard>(find.byType(SymbolFlipCard)).every((card) => !card.test && card.firstSide == SymbolCardSide.immersion),
      isTrue,
    );
    await tester.tap(byKey(CardsViewButton.buttonKey).last);
    await tester.pumpAndSettle();
    expect(tester.widgetList<SymbolFlipCard>(find.byType(SymbolFlipCard)).every((card) => card.test), isTrue);
    await tester.tap(byKey(CardsViewButton.buttonKey).last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<SymbolFlipCard>(find.byType(SymbolFlipCard))
          .every((card) => !card.test && card.firstSide == SymbolCardSide.explanation),
      isTrue,
      reason: 'the explanation is up',
    );

    await tester.tap(byKey(CardStackView.closeKey));
    await tester.pumpAndSettle();
    expect(byKey(CardStackView.viewKey), findsNothing);
  });
}
