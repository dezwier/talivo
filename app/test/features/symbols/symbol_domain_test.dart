import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/symbols/domain/drawing_verdict.dart';
import 'package:archipelago/src/features/symbols/domain/ink.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';
import 'package:archipelago/src/features/symbols/domain/trace_check.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/marked_example.dart';

import 'symbol_fixtures.dart';

void main() {
  group('lesson', () {
    test('Practice picks from the symbols still being learned: not the due, not the graduated', () {
      final learned = {'hiragana.a', 'hiragana.i', 'hiragana.u'};
      final b = board(learned: learned, due: {'hiragana.i'});
      final counts = SymbolLessonCounts.of(b);
      expect(counts.deckCards.map((c) => c.symbol), ['あ', 'い', 'う']);
      expect(counts.practiceCards.map((c) => c.symbol), ['あ', 'う']);
      for (var seed = 0; seed < 20; seed++) {
        final cards = symbolLessonCards(SymbolLessonKind.practice, counts, random: Random(seed));
        expect(cards.map((c) => c.symbol).toSet(), {'あ', 'う'});
      }
      final done = SymbolLessonCounts(
        newCards: const [],
        freshCards: const [],
        dueCards: const [],
        deckCards: [kana('a', 'あ', 'a', inDeck: true, bin: 8, graduated: true), kana('i', 'い', 'i', inDeck: true, bin: 2)],
        masteredFraction: 0.5,
      );
      expect(done.practiceCards.map((c) => c.symbol), ['い']);
    });

    test('with more than 50 due, the sounds fetched ahead are of the lowest bins: those Review asks', () {
      // Sixty due, the lowest bins at the end of the board: 20 in bin 5, 20 in bin 3, 20 in bin 1.
      final due = [
        for (var i = 0; i < 60; i++) kana('$i', 'x$i', 's$i', inDeck: true, bin: const [5, 3, 1][i ~/ 20], due: true),
      ];
      final counts = SymbolLessonCounts.of(SymbolBoard(learningLanguage: 'jp', decks: [
        SymbolDeck(key: 'hiragana', name: 'H', groups: [SymbolGroup(key: 'vowels', kind: 'basic', symbols: due)]),
      ]));
      final heard = symbolsToHearNext(counts).map((c) => c.key).toList();
      // Bin by bin, and within a bin as the board has them.
      expect(heard, [
        for (final i in [for (var i = 40; i < 60; i++) i, for (var i = 20; i < 40; i++) i, for (var i = 0; i < 10; i++) i])
          'hiragana.$i',
      ]);
      final asked = symbolLessonCards(SymbolLessonKind.review, counts).map((c) => c.key);
      expect(asked, heard.take(10));
    });

    test('New takes the next four of the picked deck, in teaching order', () {
      final b = board(learned: {'hiragana.a', 'hiragana.i'});
      expect(SymbolLessonCounts.of(b).newCards.map((c) => c.symbol), ['う', 'え', 'お', 'か']);
      expect(SymbolLessonCounts.of(b, deckKeys: {'katakana'}).newCards.map((c) => c.symbol), ['ア', 'イ', 'ウ']);
    });

    test('the symbols left to learn go on into the next deck, as the New lessons do', () {
      final counts = SymbolLessonCounts.of(board(learned: {'hiragana.a', 'hiragana.i'}));
      expect(counts.freshCards.map((c) => c.symbol), ['う', 'え', 'お', 'か', 'き', 'ア', 'イ', 'ウ']);
      expect(counts.freshCount, 8);
    });

    test('without a pick, New moves on to the next deck once the first is learned', () {
      final all = {for (final c in board().decks.first.symbols) c.key};
      expect(SymbolLessonCounts.of(board(learned: all)).newCards.first.symbol, 'ア');
    });

    test('a New lesson: discovery each, a summary, both matches, trace, then draw', () {
      final b = board();
      final cards = SymbolLessonCounts.of(b).newCards;
      final exercises =
          symbolLessonExercises(cards, kind: SymbolLessonKind.learn, pool: b.symbols.toList(), random: Random(1));
      expect(exercises.map((e) => e.type), [
        ...List.filled(4, ExerciseType.symbolDiscovery),
        ExerciseType.symbolSummary,
        ...List.filled(8, ExerciseType.symbolMatch),
        ...List.filled(4, ExerciseType.symbolTrace),
        ...List.filled(4, ExerciseType.symbolDraw),
      ]);
      final matches = exercises.where((e) => e.type == ExerciseType.symbolMatch).toList();
      expect(matches.take(4).every((e) => !e.symbolTask!.toSound), isTrue, reason: 'sound to symbol first');
      expect(matches.skip(4).every((e) => e.symbolTask!.toSound), isTrue);
      expect({for (final e in exercises) e.id}.length, exercises.length, reason: 'ids are unique');
    });

    test('a review reads each symbol, then traces the young ones and draws the older from memory', () {
      final b = board();
      final young = kana('a', 'あ', 'a', inDeck: true, bin: 2);
      final old = kana('i', 'い', 'i', inDeck: true, bin: 3);
      final exercises =
          symbolLessonExercises([young, old], kind: SymbolLessonKind.review, pool: b.symbols.toList());
      expect(exercises.take(2).every((e) => e.type == ExerciseType.symbolMatch && e.symbolTask!.toSound), isTrue);
      final writing = {for (final e in exercises.skip(2)) e.symbolTask!.card.symbol: e.type};
      expect(writing, {'あ': ExerciseType.symbolTrace, 'い': ExerciseType.symbolDraw});
    });

    test('match answers: the symbol itself among four, none sounding or looking alike', () {
      final b = board();
      final pool = b.symbols.toList();
      for (var seed = 0; seed < 20; seed++) {
        final card = pool[seed % pool.length];
        final choices = symbolMatchChoices(card, lesson: [card], pool: pool, random: Random(seed));
        expect(choices, hasLength(4));
        expect(choices.where((c) => c.key == card.key), hasLength(1));
        expect({for (final c in choices) c.sound}, hasLength(4), reason: 'あ and ア sound the same');
      }
    });

    test('the answer sent: the symbol key and symbol_* type; a summary sends nothing', () {
      final b = board();
      final cards = SymbolLessonCounts.of(b).newCards;
      final exercises = symbolLessonExercises(cards, kind: SymbolLessonKind.learn, pool: b.symbols.toList());
      final at = DateTime.utc(2026, 12, 24);
      final draw = exercises.last;
      final json = symbolAnswerFor(draw, ExerciseOutcome.neededHints, languageCode: 'jp', start: at, end: at)!.toJson();
      expect(json['symbol_key'], draw.symbolTask!.card.key);
      expect(json['exercise_type'], 'symbol_draw');
      expect(json['result'], 'hint');
      expect(json['language_code'], 'jp');
      final summary = exercises.firstWhere((e) => e.type == ExerciseType.symbolSummary);
      expect(symbolAnswerFor(summary, ExerciseOutcome.succeeded, languageCode: 'jp', start: at, end: at), isNull);
    });

    test('the bins chart counts new symbols in bin 0', () {
      final distribution = symbolLeitnerDistribution(board(learned: {'hiragana.a'}, bin: 3));
      final byBin = {for (final bin in distribution.distribution) bin.bin: bin.count};
      expect(byBin[0], 9);
      expect(byBin[3], 1);
    });
  });

  group('drawing verdict', () {
    final he = kana('he', 'へ', 'he', accept: ['ヘ']);

    test('right when the symbol is among the first three guesses', () {
      expect(drawingVerdict(he, ['く', 'へ']).read, DrawingRead.right);
      expect(drawingVerdict(he, ['a', 'b', 'c', 'へ']).read, DrawingRead.wrong);
    });

    test('an accepted look-alike counts', () {
      expect(drawingVerdict(he, ['ヘ']).read, DrawingRead.right);
    });

    test('wrong names the best guess', () {
      final verdict = drawingVerdict(he, [' く ', 'し']);
      expect(verdict.read, DrawingRead.wrong);
      expect(verdict.readAs, 'く');
    });

    test('nothing read: the learner judges', () {
      expect(drawingVerdict(he, null).read, DrawingRead.unread);
      expect(drawingVerdict(he, ['', ' ']).read, DrawingRead.unread);
    });
  });

  group('trace check', () {
    // A plus sign on a 48 grid.
    GlyphMask plus() {
      final mask = GlyphMask(48);
      for (var i = 8; i < 40; i++) {
        for (var w = 22; w < 26; w++) {
          mask.set(i, w);
          mask.set(w, i);
        }
      }
      return mask;
    }

    InkStroke line(double x1, double y1, double x2, double y2) =>
        InkStroke([InkPoint(x1, y1, 0), InkPoint(x2, y2, 100)]);

    GlyphMask ink(List<InkStroke> strokes) => inkMask(strokes, padSize: 480, size: 48);

    test('both strokes, a little off the line, pass', () {
      final result = checkTrace(plus(), ink([line(80, 250, 400, 255), line(230, 80, 235, 400)]));
      expect(result.passed, isTrue, reason: 'coverage ${result.coverage}, stray ${result.stray}');
    });

    test('one stroke of two fails and says what is missing', () {
      final result = checkTrace(plus(), ink([line(80, 240, 400, 240)]));
      expect(result.passed, isFalse);
      expect(result.coverage, lessThan(TraceResult.minCoverage));
      expect(result.missed.at(24, 10), isTrue, reason: 'the top of the vertical stroke');
      expect(result.missed.at(10, 24), isFalse);
    });

    test('scribbling over the whole square fails: too much ink away from the symbol', () {
      final scribble = [for (var y = 20.0; y < 480; y += 20) line(10, y, 470, y)];
      final result = checkTrace(plus(), ink(scribble));
      expect(result.coverage, greaterThan(TraceResult.minCoverage));
      expect(result.passed, isFalse);
    });

    test('no ink fails', () {
      expect(checkTrace(plus(), ink(const [])).passed, isFalse);
    });
  });

  group('a symbol from the API', () {
    test('a joined shape is traced only and marks its letter; the short sound of a long label', () {
      final b = SymbolCard.fromJson({
        'key': 'middle.ba', 'symbol': 'ـبـ', 'romanization': 'b', 'trace_only': true,
        'example': {'text': 'كبير', 'romanization': 'kabīr', 'mark': 1},
      });
      expect(b.traceOnly, isTrue);
      expect(b.example!.mark, 1);
      // A traced-only symbol is never drawn from memory: a new lesson ends on a second tracing.
      final types = [
        for (final e in symbolLessonExercises([b], kind: SymbolLessonKind.learn, pool: [b])) e.type,
      ];
      expect(types, isNot(contains(ExerciseType.symbolDraw)));
      expect(types.where((t) => t == ExerciseType.symbolTrace), hasLength(2));
      // The marked letter is a span of its own, held to its neighbours by zero-width joiners.
      final span = markedExample('كبير', 1, marked: const TextStyle()) as TextSpan;
      expect([for (final s in span.children!) (s as TextSpan).text], ['ك\u200D', '\u200Dب\u200D', '\u200Dير']);
      final alone = markedExample('باب', 2, marked: const TextStyle()) as TextSpan; // after alif: no join
      expect([for (final s in alone.children!) (s as TextSpan).text], ['با', 'ب']);
      expect((markedExample('باب', null, marked: const TextStyle()) as TextSpan).text, 'باب');
      // Other scripts: the whole symbol is marked, and nothing is added between letters.
      final kya = markedExample('おきゃく', 1, symbol: 'きゃ', marked: const TextStyle()) as TextSpan;
      expect([for (final s in kya.children!) (s as TextSpan).text], ['お', 'きゃ', 'く']);
      final de = markedExample('вода', 2, symbol: 'д', marked: const TextStyle()) as TextSpan;
      expect([for (final s in de.children!) (s as TextSpan).text], ['во', 'д', 'а']);
      final kho = SymbolCard.fromJson(
          {'key': 'consonants.kho_khwai', 'symbol': 'ค', 'romanization': 'kh', 'label': 'kh (buffalo)'});
      expect(kho.sound, 'kh (buffalo)');
      expect(kho.shortSound, 'kh');
    });

    test('the board carries the handwriting model, also when filtered', () {
      final b = SymbolBoard.fromJson({
        'learning_language': 'sr',
        'handwriting_model': 'sr-Cyrl',
        'decks': [
          {'key': 'a', 'name': 'A', 'groups': <dynamic>[]},
          {'key': 'b', 'name': 'B', 'groups': <dynamic>[]},
        ],
      });
      expect(b.handwritingModel, 'sr-Cyrl');
      expect(b.only({'a'}).handwritingModel, 'sr-Cyrl');
    });
  });
}
