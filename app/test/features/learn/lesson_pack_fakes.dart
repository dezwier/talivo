import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';

/// A pack of made-up lessons, for tests. Every exercise has its own id and concept; [due] is the
/// fetch's `due_cards_count`.
LessonPack packOf(
  String cardMode, {
  int lessons = 1,
  int? cardsEach,
  int due = 0,
  String scope = '',
  DateTime? fetchedAt,
}) {
  final perLesson = cardsEach ?? LessonPackSize.of(cardMode).lesson;
  return LessonPack(
    cardMode: cardMode,
    scope: scope,
    fetchedAt: fetchedAt ?? DateTime.now(),
    lessons: [
      for (var lesson = 0; lesson < lessons; lesson++)
        _lessonOf(cardMode, first: lesson * perLesson + 1, cards: perLesson),
    ],
    counts: {'due_cards_count': due, 'native_language': 'en'},
  );
}

PackLesson _lessonOf(String cardMode, {required int first, required int cards}) {
  final concepts = [
    for (var id = first; id < first + cards; id++) <String, dynamic>{'id': id},
  ];
  return PackLesson(
    concepts: concepts,
    exercises: [
      for (final concept in concepts)
        {'id': '$cardMode-${concept['id']}', 'type': 'discovery', 'concept': concept},
    ],
  );
}
