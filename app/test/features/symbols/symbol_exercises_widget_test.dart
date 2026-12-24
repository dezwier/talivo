import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/drawing_pad.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_discovery_exercise_widget.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_draw_exercise_widget.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_exercise_frame.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_match_exercise_widget.dart';

import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_flip_card.dart';

import '../../support/pump_app.dart';
import 'symbol_fixtures.dart';

void main() {
  late SymbolAudioService realAudio;

  setUp(() {
    AnswerSounds.debugOnPlay = (_) {};
    realAudio = SymbolAudioService.instance;
    SymbolAudioService.instance = SymbolAudioService(player: (_) async {});
  });

  tearDown(() {
    AnswerSounds.debugOnPlay = null;
    SymbolAudioService.instance = realAudio;
  });

  Finder byKey(String key) => find.byKey(ValueKey<String>(key));

  final a = kana('a', 'あ', 'a');
  final i = kana('i', 'い', 'i');
  final u = kana('u', 'う', 'u');
  final e = kana('e', 'え', 'e');

  group('match', () {
    Future<List<ExerciseOutcome>> pump(WidgetTester tester, {required bool toSound}) async {
      final outcomes = <ExerciseOutcome>[];
      await tester.pumpWidget(localizedApp(SymbolMatchExerciseWidget(
        exercise: Exercise.symbol(ExerciseType.symbolMatch, SymbolTask(card: a, cards: [i, a, u, e], toSound: toSound)),
        learningLanguage: 'jp',
        onComplete: () {},
        onExerciseComplete: (_, outcome, {hintCount, failureReason}) => outcomes.add(outcome),
      )));
      return outcomes;
    }

    testWidgets('symbol to sound: the right pick at once is a success', (tester) async {
      final outcomes = await pump(tester, toSound: true);
      expect(find.text('あ'), findsOneWidget);
      await tester.tap(byKey(SymbolMatchExerciseWidget.optionKey(a.key)));
      await tester.pump();
      expect(outcomes, [ExerciseOutcome.succeeded]);

      // Answered: the symbol's card, open on its explanation, turns to its front and back.
      await tester.pumpAndSettle();
      expect(byKey(SymbolLessonCard.cardKey), findsOneWidget);
      expect(byKey(SymbolMatchExerciseWidget.optionKey(i.key)), findsNothing);
      expect(byKey(SymbolFlipCard.sideKey(SymbolCardSide.explanation)), findsOneWidget);
      final card = tester.getRect(byKey(SymbolFlipCard.cardKey));
      await tester.tapAt(Offset(card.right - 30, card.top + 40));
      await tester.pumpAndSettle();
      expect(byKey(SymbolFlipCard.sideKey(SymbolCardSide.immersion)), findsOneWidget);
    });

    testWidgets('a new symbol is its card, front first, to turn', (tester) async {
      await tester.pumpWidget(localizedApp(SymbolDiscoveryExerciseWidget(
        exercise: Exercise.symbol(ExerciseType.symbolDiscovery, SymbolTask(card: a)),
        learningLanguage: 'jp',
      )));
      await tester.pumpAndSettle();
      expect(byKey(SymbolFlipCard.sideKey(SymbolCardSide.immersion)), findsOneWidget);
      final card = tester.getRect(byKey(SymbolFlipCard.cardKey));
      await tester.tapAt(Offset(card.right - 30, card.top + 40));
      await tester.pumpAndSettle();
      expect(byKey(SymbolFlipCard.sideKey(SymbolCardSide.explanation)), findsOneWidget);
    });

    testWidgets('sound to symbol: a wrong first pick is the answer, and picking goes on', (tester) async {
      final outcomes = await pump(tester, toSound: false);
      expect(find.text('あ'), findsOneWidget, reason: 'only as an option');
      await tester.tap(byKey(SymbolMatchExerciseWidget.optionKey(i.key)));
      await tester.pump();
      await tester.tap(byKey(SymbolMatchExerciseWidget.optionKey(a.key)));
      await tester.pump();
      expect(outcomes, [ExerciseOutcome.failed], reason: 'the later right pick does not undo it');
    });
  });

  group('draw', () {
    Future<List<ExerciseOutcome>> pump(WidgetTester tester, FakeReader reader, {bool trace = false}) async {
      final outcomes = <ExerciseOutcome>[];
      await tester.pumpWidget(localizedApp(SymbolDrawExerciseWidget(
        exercise: Exercise.symbol(trace ? ExerciseType.symbolTrace : ExerciseType.symbolDraw, SymbolTask(card: a)),
        learningLanguage: 'jp',
        reader: reader,
        onComplete: () {},
        onExerciseComplete: (_, outcome, {hintCount, failureReason}) => outcomes.add(outcome),
      )));
      return outcomes;
    }

    Future<void> scribble(WidgetTester tester) async {
      final pad = byKey(DrawingPad.padKey);
      final gesture = await tester.startGesture(tester.getCenter(pad) - const Offset(40, 40));
      await gesture.moveBy(const Offset(40, 40));
      await gesture.moveBy(const Offset(40, 40));
      await gesture.up();
      await tester.pump();
    }

    Future<void> check(WidgetTester tester) async {
      await tester.tap(byKey(SymbolDrawExerciseWidget.checkKey));
      await tester.pumpAndSettle();
    }

    testWidgets('Check does nothing until something is drawn', (tester) async {
      final reader = FakeReader(['あ']);
      await pump(tester, reader);
      expect(tester.widget<FilledButton>(byKey(SymbolDrawExerciseWidget.checkKey)).onPressed, isNull);
      await scribble(tester);
      expect(tester.widget<FilledButton>(byKey(SymbolDrawExerciseWidget.checkKey)).onPressed, isNotNull);
    });

    testWidgets('read as the symbol: a success', (tester) async {
      final reader = FakeReader(['お', 'あ']);
      final outcomes = await pump(tester, reader);
      await scribble(tester);
      await check(tester);
      expect(outcomes, [ExerciseOutcome.succeeded]);
    });

    testWidgets('after Show, a right drawing counts as a hint', (tester) async {
      final reader = FakeReader(['あ']);
      final outcomes = await pump(tester, reader);
      await tester.tap(byKey(SymbolDrawExerciseWidget.showKey));
      await tester.pump();
      await scribble(tester);
      await check(tester);
      expect(outcomes, [ExerciseOutcome.neededHints]);
    });

    testWidgets('read as another symbol: a fail that says so, and can be marked correct', (tester) async {
      final reader = FakeReader(['お']);
      final outcomes = await pump(tester, reader);
      await scribble(tester);
      await check(tester);
      expect(outcomes, [ExerciseOutcome.failed]);
      expect(find.textContaining('お'), findsOneWidget);
      await tester.tap(find.text('Mark as correct'));
      await tester.pump();
      expect(outcomes.last, ExerciseOutcome.succeeded);
    });

    testWidgets('no reader: the symbol shows and the learner says how it went', (tester) async {
      final reader = FakeReader(null);
      final outcomes = await pump(tester, reader);
      await scribble(tester);
      await check(tester);
      expect(outcomes, isEmpty);
      await tester.tap(byKey(SymbolDrawExerciseWidget.notYetKey));
      await tester.pump();
      expect(outcomes, [ExerciseOutcome.failed]);
    });

    testWidgets('Skip is a fail', (tester) async {
      final outcomes = await pump(tester, FakeReader(['あ']));
      await tester.tap(byKey(SymbolDrawExerciseWidget.skipKey));
      await tester.pump();
      expect(outcomes, [ExerciseOutcome.failed]);
    });

    testWidgets('trace: a stroke that misses most of the symbol is not accepted, and the reader is not asked',
        (tester) async {
      final reader = FakeReader(['あ']);
      final outcomes = await pump(tester, reader, trace: true);
      await tester.runAsync(() async {
        await scribble(tester);
        await tester.tap(byKey(SymbolDrawExerciseWidget.checkKey));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      expect(outcomes, isEmpty);
      expect(reader.asked, 0);
      expect(tester.widget<Text>(byKey(SymbolDrawExerciseWidget.noteKey)).data, isNotEmpty);
    });
  });
}
