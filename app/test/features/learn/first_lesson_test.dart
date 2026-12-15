import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/learn/domain/first_lesson.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

LeitnerDistribution _dist(
        {int newCards = 100, List<LeitnerBinData> bins = const []}) =>
    LeitnerDistribution(
      languageCode: 'hr',
      distribution: bins,
      newConceptsCount: newCards,
      graduationBin: 8,
    );

void main() {
  group('FirstLesson.isDue', () {
    test('a learner with only new cards gets the first lesson', () {
      expect(FirstLesson.isDue(_dist()), isTrue);
    });

    test('not before the counts are in', () {
      expect(FirstLesson.isDue(null), isFalse);
    });

    test('not when there is nothing new to learn', () {
      expect(FirstLesson.isDue(_dist(newCards: 0)), isFalse);
    });

    test('not for a learner who has started cards', () {
      final learning = [
        LeitnerBinData(bin: 1, count: 3, countDue: 0, countNotDue: 3)
      ];
      expect(FirstLesson.isDue(_dist(bins: learning)), isFalse);
      final graduated = [
        LeitnerBinData(bin: 8, count: 1, countDue: 0, countNotDue: 1)
      ];
      expect(FirstLesson.isDue(_dist(bins: graduated)), isFalse);
    });

    test('empty bins do not count as started', () {
      final empty = [
        LeitnerBinData(bin: 1, count: 0, countDue: 0, countNotDue: 0)
      ];
      expect(FirstLesson.isDue(_dist(bins: empty)), isTrue);
    });
  });

  group('FirstLesson.claim', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('once per user', () async {
      expect(await FirstLesson.claim(7), isTrue);
      expect(await FirstLesson.claim(7), isFalse);
      expect(await FirstLesson.claim(8), isTrue);
    });
  });

  group('FirstLesson.claimTips', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('only after the first lesson started by itself, and once', () async {
      expect(await FirstLesson.claimTips(7), isFalse);
      await FirstLesson.claim(7);
      expect(await FirstLesson.claimTips(7), isTrue);
      expect(await FirstLesson.claimTips(7), isFalse);
    });
  });

  group('FirstLesson.hasStarted', () {
    test('cards learning or graduated', () {
      expect(FirstLesson.hasStarted(null), isFalse);
      expect(FirstLesson.hasStarted(_dist()), isFalse);
      final learning = [
        LeitnerBinData(bin: 1, count: 4, countDue: 0, countNotDue: 4)
      ];
      expect(FirstLesson.hasStarted(_dist(bins: learning)), isTrue);
    });
  });

  test('the intro is taken once', () {
    expect(FirstLesson.takeIntro(), isFalse);
    FirstLesson.markIntro();
    expect(FirstLesson.takeIntro(), isTrue);
    expect(FirstLesson.takeIntro(), isFalse);
  });
}
