import 'dart:math';

import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';

/// How many cards a pack asks for, and how many make a lesson.
class LessonPackSize {
  final int cards;
  final int lesson;

  const LessonPackSize._(this.cards, this.lesson);

  /// The sizes of [cardMode]: `learned`, `new` or `practice`.
  static LessonPackSize of(String cardMode) => switch (cardMode) {
        'new' => const LessonPackSize._(20, 4),
        'practice' => const LessonPackSize._(100, 20),
        _ => const LessonPackSize._(50, 10),
      };
}

/// One lesson of a pack, as the API sent it.
class PackLesson {
  final List<Map<String, dynamic>> concepts;

  /// Raw `/lessons/generate-exercises` items.
  final List<Map<String, dynamic>> exercises;

  const PackLesson({required this.concepts, required this.exercises});

  Map<String, dynamic> toJson() => {'concepts': concepts, 'exercises': exercises};

  static PackLesson? _fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final concepts = _maps(json['concepts']);
    final exercises = _maps(json['exercises']);
    if (concepts == null || exercises == null) return null;
    return PackLesson(concepts: concepts, exercises: exercises);
  }

  static List<Map<String, dynamic>>? _maps(Object? json) {
    if (json is! List || json.any((item) => item is! Map<String, dynamic>)) return null;
    return json.cast<Map<String, dynamic>>().toList();
  }
}

/// The lessons a device keeps for one mode.
class LessonPack {
  static const Duration _maxAge = Duration(hours: 24);
  static const Set<String> _cardModes = {'learned', 'new', 'practice'};

  /// `learned`, `new` or `practice`.
  final String cardMode;

  /// The filters it was fetched for.
  final String scope;
  final DateTime fetchedAt;

  /// Still to do; practice: the pool, cut in lessons.
  final List<PackLesson> lessons;

  /// The `/lessons/generate` counts and `native_language`.
  final Map<String, dynamic> counts;

  /// Cards of lessons taken out since [fetchedAt].
  final int usedCards;

  /// Fetched for one lesson only, to start at once: the next top-up replaces it.
  final bool partial;

  const LessonPack({
    required this.cardMode,
    required this.scope,
    required this.fetchedAt,
    required this.lessons,
    required this.counts,
    this.usedCards = 0,
    this.partial = false,
  });

  bool get _isPractice => cardMode == 'practice';

  bool get hasLesson => lessons.isNotEmpty;

  /// [partial], less than one lesson left, older than 24 hours (or fetched in the future), or another scope.
  bool needsTopUp({required String scope, required DateTime now}) {
    final age = now.difference(fetchedAt);
    return partial || !hasLesson || age.isNegative || age > _maxAge || scope != this.scope;
  }

  /// The lesson to start: the first one; for practice, one drawn from the whole pool.
  PackLesson? next({Random? random}) {
    if (!hasLesson) return null;
    if (!_isPractice) return lessons.first;
    final exercises = [for (final lesson in lessons) ...lesson.exercises]..shuffle(random);
    final drawn = exercises.take(LessonPackSize.of(cardMode).lesson).toList();
    final concepts = {
      for (final lesson in lessons)
        for (final concept in lesson.concepts) '${concept.conceptId}': concept,
    };
    final drawnIds = {
      for (final exercise in drawn)
        if (exercise['concept'] case final Map<String, dynamic> concept) '${concept.conceptId}',
    };
    return PackLesson(
      concepts: [
        for (final id in drawnIds)
          if (concepts[id] case final concept?) concept,
      ],
      exercises: drawn,
    );
  }

  /// Without its first lesson (practice: unchanged).
  LessonPack afterLessonUsed() {
    if (_isPractice || !hasLesson) return this;
    return LessonPack(
      cardMode: cardMode,
      scope: scope,
      fetchedAt: fetchedAt,
      lessons: lessons.sublist(1),
      counts: counts,
      usedCards: usedCards + lessons.first.concepts.length,
      partial: partial,
    );
  }

  /// `due_cards_count` of the fetch minus [usedCards], not below 0.
  int get dueCardsLeft => max(0, (counts['due_cards_count'] as int? ?? 0) - usedCards);

  Map<String, dynamic> toJson() => {
        'cardMode': cardMode,
        'scope': scope,
        'fetchedAt': fetchedAt.toIso8601String(),
        'lessons': [for (final lesson in lessons) lesson.toJson()],
        'counts': counts,
        'usedCards': usedCards,
        'partial': partial,
      };

  /// Null for anything that is not a pack.
  static LessonPack? fromJson(Object? json) {
    if (json
        case {
          'cardMode': final String cardMode,
          'scope': final String scope,
          'fetchedAt': final String fetchedAtText,
          'lessons': final List<dynamic> lessonList,
          'counts': final Map<String, dynamic> counts,
          'usedCards': final int usedCards,
        }) {
      final fetchedAt = DateTime.tryParse(fetchedAtText);
      final lessons = lessonList.map(PackLesson._fromJson).nonNulls.toList();
      final dueCards = counts['due_cards_count'];
      if (!_cardModes.contains(cardMode) ||
          fetchedAt == null ||
          lessons.length != lessonList.length ||
          (dueCards != null && dueCards is! int)) {
        return null;
      }
      return LessonPack(
        cardMode: cardMode,
        scope: scope,
        fetchedAt: fetchedAt,
        lessons: lessons,
        counts: counts,
        usedCards: usedCards,
        partial: json['partial'] == true,
      );
    }
    return null;
  }
}
