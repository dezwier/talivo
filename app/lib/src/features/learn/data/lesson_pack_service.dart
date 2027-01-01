import 'dart:math';

import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';

/// What `LearnService.getNewCards` needs besides the mode and size: the controller fills it.
typedef PackRequest = Future<Map<String, dynamic>> Function({required String cardMode, required int maxN});

/// Fetches a lesson pack: one batch of cards, cut in lessons that each get their exercises.
class LessonPackService {
  /// A new pack for [cardMode], or null when nothing could be fetched. With [cards], of that many
  /// cards instead of the mode's pack size. That one, and one cut short by a request for
  /// exercises that failed, is [LessonPack.partial]. Never throws.
  static Future<LessonPack?> fetch({
    required String cardMode,
    required String scope,
    required PackRequest request,
    int? cards,
    DateTime? now,
  }) async {
    try {
      final fetchedAt = now ?? DateTime.now();
      final size = LessonPackSize.of(cardMode);
      final result = await request(cardMode: cardMode, maxN: cards ?? size.cards);
      if (result['success'] != true) return null;

      final concepts = result['concepts'] as List<Map<String, dynamic>>;
      final dueConceptIds = result['due_concept_ids'] as List<int>?;
      final isPractice = cardMode == 'practice';

      final lessons = <PackLesson>[];
      for (var start = 0; start < concepts.length; start += size.lesson) {
        final lessonCards = concepts.sublist(start, min(start + size.lesson, concepts.length));
        final answer = await LearnService.generateExercises(
          concepts: lessonCards,
          cardMode: isPractice ? 'learned' : cardMode,
          dueConceptIds: dueConceptIds,
          lessonFlow: isPractice ? 'practice_swipe' : null,
        );
        final exercises = answer['exercises'] as List<Map<String, dynamic>>?;
        if (exercises == null || exercises.isEmpty) break;
        lessons.add(PackLesson(concepts: lessonCards, exercises: exercises));
      }
      if (concepts.isNotEmpty && lessons.isEmpty) return null;

      return LessonPack(
        cardMode: cardMode,
        scope: scope,
        fetchedAt: fetchedAt,
        lessons: lessons,
        counts: {...result}
          ..remove('success')
          ..remove('concepts')
          ..remove('due_concept_ids'),
        partial: (cards != null && cards < size.cards) || lessons.length * size.lesson < concepts.length,
      );
    } catch (_) {
      return null;
    }
  }
}
