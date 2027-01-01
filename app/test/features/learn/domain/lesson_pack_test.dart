import 'dart:convert';
import 'dart:math';

import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lesson_pack_fakes.dart';

void main() {
  test('sizes', () {
    expect((LessonPackSize.of('learned').cards, LessonPackSize.of('learned').lesson), (50, 10));
    expect((LessonPackSize.of('new').cards, LessonPackSize.of('new').lesson), (20, 4));
    expect((LessonPackSize.of('practice').cards, LessonPackSize.of('practice').lesson), (100, 20));
  });

  test('a review lesson is used once', () {
    final pack = packOf('learned', lessons: 3, cardsEach: 10, due: 34);
    final after = pack.afterLessonUsed();
    expect(after.lessons.length, 2);
    expect(after.next()!.exercises.first['id'], pack.lessons[1].exercises.first['id']);
    expect(after.dueCardsLeft, 24);
  });

  test('the due count does not go below zero', () {
    expect(packOf('learned', due: 3).afterLessonUsed().dueCardsLeft, 0);
  });

  test('only a review lesson takes its cards off the due count', () {
    final after = packOf('new', lessons: 2, due: 9).afterLessonUsed();
    expect(after.usedCards, 4);
    expect(after.dueCardsLeft, 9);
  });

  test('an outdated pack keeps its lessons and needs a top-up', () {
    final pack = packOf('new', lessons: 2, scope: 's');
    expect(pack.needsTopUp(scope: 's', now: DateTime.now()), isFalse);
    expect(pack.outdated().needsTopUp(scope: 's', now: DateTime.now()), isTrue);
    expect(pack.outdated().lessons, pack.lessons);
  });

  test('practice never runs out and draws 20 from the pool', () {
    final pack = packOf('practice', lessons: 5, cardsEach: 20);
    final lesson = pack.afterLessonUsed().next(random: Random(1))!;
    expect(lesson.exercises.length, 20);
    expect(lesson.exercises.map((e) => e['id']).toSet().length, 20);
    expect(lesson.concepts.length, 20);
    expect(
      lesson.concepts.map((c) => c['id']).toList(),
      lesson.exercises.map((e) => (e['concept'] as Map)['id']).toList(),
    );
    expect(pack.afterLessonUsed().lessons.length, 5);
  });

  test('a pool smaller than a lesson gives what it has', () {
    expect(packOf('practice', lessons: 1, cardsEach: 7).next()!.exercises.length, 7);
  });

  test('an empty pack has no lesson', () {
    for (final mode in ['learned', 'practice']) {
      final pack = packOf(mode, lessons: 0);
      expect(pack.hasLesson, isFalse);
      expect(pack.next(), isNull);
      expect(pack.afterLessonUsed().lessons, isEmpty);
    }
  });

  test('when a pack needs a top-up', () {
    final now = DateTime(2027, 1, 2, 12);
    final fresh = packOf('new', lessons: 2, cardsEach: 4, scope: 's', fetchedAt: now.subtract(const Duration(hours: 23)));
    expect(fresh.needsTopUp(scope: 's', now: now), isFalse);
    expect(fresh.needsTopUp(scope: 'other', now: now), isTrue);
    expect(packOf('new', lessons: 0, scope: 's', fetchedAt: now).needsTopUp(scope: 's', now: now), isTrue);
    expect(packOf('new', lessons: 2, scope: 's', fetchedAt: now.subtract(const Duration(hours: 25))).needsTopUp(scope: 's', now: now), isTrue);
    expect(packOf('new', lessons: 2, scope: 's', fetchedAt: now.add(const Duration(hours: 1))).needsTopUp(scope: 's', now: now), isTrue);
  });

  test('a pack survives being written as JSON', () {
    final pack = packOf('learned', lessons: 3, due: 34, scope: 's').afterLessonUsed();
    final read = LessonPack.fromJson(jsonDecode(jsonEncode(pack.toJson())))!;
    expect(read.toJson(), pack.toJson());
    expect(read.dueCardsLeft, 24);
  });

  test('a partial pack needs a top-up while it has a lesson, also after a restart', () {
    final json = packOf('practice', scope: 's').toJson();
    bool needsTopUp(Map<String, dynamic> json) => LessonPack.fromJson(jsonDecode(jsonEncode(json)))!
        .needsTopUp(scope: 's', now: DateTime.now());
    expect(needsTopUp({...json, 'partial': true}), isTrue);
    expect(needsTopUp({...json}..remove('partial')), isFalse);
  });

  group('a pack without one of its cards', () {
    test('loses the card and its exercises, and counts no card as used', () {
      final pack = packOf('new', lessons: 2, cardsEach: 4, due: 9);
      final left = pack.withoutCard(2);
      expect(left.lessons.first.concepts.map((c) => c['id']), [1, 3, 4]);
      expect(left.lessons.first.exercises.map((e) => e['id']), ['new-1', 'new-3', 'new-4']);
      expect(left.lessons.last, same(pack.lessons.last));
      expect(left.usedCards, 0);
      expect(left.dueCardsLeft, 9);
      expect(pack.lessons.first.concepts, hasLength(4));
    });

    test('counts the card as used when told so, once', () {
      final left = packOf('learned', due: 9).withoutCard(2, used: true);
      expect(left.dueCardsLeft, 8);
      expect(left.withoutCard(2, used: true), same(left));
    });

    test('loses a lesson that has no other card', () {
      final pack = packOf('new', lessons: 2, cardsEach: 1);
      expect(pack.withoutCard(1).lessons, [same(pack.lessons.last)]);
    });

    test('is the same pack when the card is not in it', () {
      final pack = packOf('new');
      expect(pack.withoutCard(99), same(pack));
    });

    test('no longer shows the card in the summary; as a wrong answer it stays', () {
      final cards = [for (final id in [1, 2]) <String, dynamic>{'id': id}];
      Map<String, dynamic> exercise(String type, Map<String, dynamic> concept) =>
          {'id': type, 'type': type, 'concept': concept, 'exerciseData': <String, dynamic>{'all_concepts': cards}};
      final pack = LessonPack(
        cardMode: 'new',
        scope: '',
        fetchedAt: DateTime(2027),
        counts: const {},
        lessons: [
          PackLesson(concepts: cards, exercises: [
            exercise('summary', <String, dynamic>{}),
            exercise('match_info_image', cards.last),
          ]),
        ],
      );
      final [summary, match] = pack.withoutCard(1).lessons.single.exercises;
      expect(summary['exerciseData'], {'all_concepts': [cards.last]});
      expect(match['exerciseData'], {'all_concepts': cards});
    });
  });

  test('what is not a pack reads as none', () {
    expect(LessonPack.fromJson({'cardMode': 'new'}), isNull);
    expect(LessonPack.fromJson('x'), isNull);
    expect(LessonPack.fromJson(null), isNull);
    final json = packOf('new', lessons: 2, cardsEach: 4).toJson();
    expect(LessonPack.fromJson({...json, 'fetchedAt': 'yesterday'}), isNull);
    expect(LessonPack.fromJson({...json, 'lessons': [<String, dynamic>{}]}), isNull);
    expect(
      LessonPack.fromJson({
        ...json,
        'lessons': [
          {'concepts': [1], 'exercises': <dynamic>[]},
        ],
      }),
      isNull,
    );
    expect(LessonPack.fromJson(jsonDecode(jsonEncode(json)))!.lessons.length, 2);
  });
}
