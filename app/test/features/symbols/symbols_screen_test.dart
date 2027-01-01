import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:lfd_sounds/lfd_sounds.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_sheet.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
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
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_match_exercise_widget.dart';

import '../../support/pump_app.dart';
import '../course/course_fakes.dart' show mockAudioPlayerChannels;
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_board_tile.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_tile.dart';

import 'symbol_fixtures.dart';

class _FakeSymbols implements SymbolsService {
  _FakeSymbols(this.shown);

  SymbolBoard shown;
  int boardCalls = 0;

  @override
  Future<ApiAnswer<SymbolBoard>> board({required String nativeLanguage, required String learningLanguage}) async {
    boardCalls++;
    return (value: shown, keep: (_) async {});
  }

  @override
  Future<SymbolBoard?> keptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) async =>
      null;

  @override
  Future<bool> hasSymbols({required String learningLanguage}) async => true;

  @override
  Future<String> audioUrl({required String learningLanguage, required String key}) async => 'clip';
}

void main() {
  late AuthProvider auth;
  late List<PendingLesson> sent;
  late SymbolAudioService realAudio;
  late HandwritingReader realReader;
  final originalSend = LessonService.send;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SymbolsView.instance.value = SymbolsViewMode.both;
    LessonOutboxStore.debugReset();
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
    SymbolAudioService.instance = SymbolAudioService(player: (_) async {});
  });

  tearDown(() {
    auth.dispose();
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
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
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
