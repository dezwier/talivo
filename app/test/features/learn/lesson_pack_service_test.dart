import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_pack_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lesson_pack_fakes.dart';

void main() {
  final realPost = LearnService.post;
  tearDown(() => LearnService.post = realPost);

  test('a review pack asks 50 cards and cuts them in lessons of 10', () async {
    final calls = fakeApi(concepts: 34);
    final now = DateTime(2027, 1, 1, 12);
    final pack = await LessonPackService.fetch(
        cardMode: 'learned', scope: 's', request: requestFor(calls), now: now);
    expect(calls.generate.single['max_n'], 50);
    expect(calls.generate.single['card_mode'], 'learned');
    expect(pack!.lessons.map((l) => l.concepts.length), [10, 10, 10, 4]);
    expect(calls.generateExercises.length, 4);
    expect(pack.counts['due_cards_count'], 34);
    expect(pack.cardMode, 'learned');
    expect(pack.scope, 's');
    expect(pack.fetchedAt, now);
    expect(pack.usedCards, 0);
  });

  test('a fetch of one lesson makes one lesson, and the pack says it is partial', () async {
    final calls = fakeApi(concepts: 10);
    final pack = await LessonPackService.fetch(
        cardMode: 'learned', scope: 's', request: requestFor(calls), cards: 10);
    expect(calls.generate.single['max_n'], 10);
    expect(calls.generateExercises, hasLength(1));
    expect(pack!.lessons, hasLength(1));
    expect(pack.partial, isTrue);

    final whole = await LessonPackService.fetch(cardMode: 'learned', scope: 's', request: requestFor(calls));
    expect(whole!.partial, isFalse);
  });

  test('lessons keep the order of the cards and the exercises as sent', () async {
    final calls = fakeApi(concepts: 6);
    final pack = await LessonPackService.fetch(cardMode: 'new', scope: 's', request: requestFor(calls));
    expect(pack!.lessons.map((l) => [for (final c in l.concepts) c['id']]), [
      [1, 2, 3, 4],
      [5, 6],
    ]);
    expect(pack.lessons.last.exercises, [
      {'id': 'exercise-5', 'type': 'discovery', 'concept': {'id': 5}},
      {'id': 'exercise-6', 'type': 'discovery', 'concept': {'id': 6}},
    ]);
    for (final body in calls.generateExercises) {
      expect(body['card_mode'], 'new');
      expect(body.containsKey('lesson_flow'), isFalse);
      expect(body['due_concept_ids'], [1, 2, 3, 4, 5, 6]);
    }
  });

  test('the counts are what generate answered besides the cards', () async {
    final pack =
        await LessonPackService.fetch(cardMode: 'new', scope: 's', request: requestFor(fakeApi(concepts: 4)));
    expect(pack!.counts, {
      'native_language': 'en',
      'total_concepts_count': 4,
      'filtered_concepts_count': 4,
      'filtered_cards_count': 4,
      'concepts_with_both_languages_count': 4,
      'concepts_without_cards_count': 0,
      'due_cards_count': 4,
    });
  });

  test('practice asks 100 with the swipe flow', () async {
    final calls = fakeApi(concepts: 100);
    await LessonPackService.fetch(cardMode: 'practice', scope: 's', request: requestFor(calls));
    expect(calls.generate.single['max_n'], 100);
    expect(calls.generateExercises.first['card_mode'], 'learned');
    expect(calls.generateExercises.first['lesson_flow'], 'practice_swipe');
  });

  test('a failed exercises request keeps the lessons made so far', () async {
    final calls = fakeApi(concepts: 20, failExercisesAt: 3);
    final pack = await LessonPackService.fetch(cardMode: 'new', scope: 's', request: requestFor(calls));
    expect(pack!.lessons.length, 2);
    expect(pack.partial, isTrue); // the next top-up completes it
    expect(calls.generateExercises.length, 3);
  });

  test('a lesson without exercises is not kept and ends the fetch', () async {
    final calls = fakeApi(concepts: 20, noExercisesAt: 2);
    final pack = await LessonPackService.fetch(cardMode: 'new', scope: 's', request: requestFor(calls));
    expect(pack!.lessons.length, 1);
    expect(pack.partial, isTrue);
    expect(calls.generateExercises.length, 2);
  });

  test('nothing made is no pack', () async {
    for (final api in [
      fakeApi(concepts: 20, failExercisesAt: 1),
      fakeApi(concepts: 20, noExercisesAt: 1),
      fakeApi(failGenerate: true),
    ]) {
      expect(await LessonPackService.fetch(cardMode: 'new', scope: 's', request: requestFor(api)), isNull);
    }
  });

  test('a request that throws is no pack', () async {
    final pack = await LessonPackService.fetch(
        cardMode: 'new', scope: 's', request: ({required cardMode, required maxN}) => throw StateError('x'));
    expect(pack, isNull);
  });

  test('nothing due is an empty pack', () async {
    final calls = fakeApi(concepts: 0);
    final pack = await LessonPackService.fetch(cardMode: 'learned', scope: 's', request: requestFor(calls));
    expect(pack!.lessons, isEmpty);
    expect(calls.generateExercises, isEmpty);
  });
}
