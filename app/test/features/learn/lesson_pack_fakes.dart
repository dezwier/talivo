import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_pack_service.dart';
import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';

/// A pack of made-up lessons, for tests. Every exercise has its own id and concept; [due] is the
/// fetch's `due_cards_count`. With [lemmasFrom], card `n` has learning lemma `lemmasFrom + n`, with
/// an audio link.
LessonPack packOf(
  String cardMode, {
  int lessons = 1,
  int? cardsEach,
  int due = 0,
  String scope = '',
  DateTime? fetchedAt,
  int? lemmasFrom,
}) {
  final perLesson = cardsEach ?? LessonPackSize.of(cardMode).lesson;
  return LessonPack(
    cardMode: cardMode,
    scope: scope,
    fetchedAt: fetchedAt ?? DateTime.now(),
    lessons: [
      for (var lesson = 0; lesson < lessons; lesson++)
        _lessonOf(cardMode, first: lesson * perLesson + 1, cards: perLesson, lemmasFrom: lemmasFrom),
    ],
    counts: {'due_cards_count': due, 'native_language': 'en'},
  );
}

/// The learning lemma [id] of a made-up card, with its clip's link.
Map<String, dynamic> _lemma(int id) =>
    {'id': id, 'translation': 'mot $id', 'language_code': 'fr', 'audio_path': 'https://media.talivo.org/a/$id.mp3'};

PackLesson _lessonOf(String cardMode, {required int first, required int cards, int? lemmasFrom}) {
  final concepts = [
    for (var id = first; id < first + cards; id++)
      <String, dynamic>{'id': id, if (lemmasFrom != null) 'learning_lemma': _lemma(lemmasFrom + id)},
  ];
  return PackLesson(
    concepts: concepts,
    exercises: [
      for (final concept in concepts)
        {'id': '$cardMode-${concept['id']}', 'type': 'discovery', 'concept': concept},
    ],
  );
}

/// A made-up lesson API: [concepts] cards, all due, and one exercise per card. It records the
/// bodies it is sent.
class FakeApi {
  final int concepts;
  final bool failGenerate;

  /// The `generate-exercises` request (from 1) that fails.
  final int? failExercisesAt;

  /// The `generate-exercises` request (from 1) that answers no exercises.
  final int? noExercisesAt;

  /// With it, card `n` has an image and learning lemma `mediaFrom + n`, with an audio link.
  final int? mediaFrom;

  final List<Map<String, dynamic>> generate = [];
  final List<Map<String, dynamic>> generateExercises = [];

  FakeApi._(this.concepts, this.failGenerate, this.failExercisesAt, this.noExercisesAt, this.mediaFrom);

  Future<dynamic> _post(String path, Map<String, dynamic> body) async {
    switch (path) {
      case '/lessons/generate':
        generate.add(body);
        if (failGenerate) throw Exception('generate failed');
        return <String, dynamic>{
          'concepts': [
            for (var id = 1; id <= concepts; id++)
              <String, dynamic>{
                'id': id,
                if (mediaFrom case final from?) ...{
                  'image_url': 'https://media.talivo.org/assets/$id.webp',
                  'learning_lemma': _lemma(from + id),
                },
              },
          ],
          'native_language': 'en',
          'total_concepts_count': concepts,
          'filtered_concepts_count': concepts,
          'filtered_cards_count': concepts,
          'concepts_with_both_languages_count': concepts,
          'concepts_without_cards_count': 0,
          'due_concept_ids': [for (var id = 1; id <= concepts; id++) id],
          'due_cards_count': concepts,
        };
      case '/lessons/generate-exercises':
        generateExercises.add(body);
        if (generateExercises.length == failExercisesAt) throw Exception('exercises failed');
        return <String, dynamic>{
          'exercises': [
            if (generateExercises.length != noExercisesAt)
              for (final concept in body['concepts'] as List<Map<String, dynamic>>)
                <String, dynamic>{'id': 'exercise-${concept['id']}', 'type': 'discovery', 'concept': concept},
          ],
        };
      default:
        throw StateError('Unexpected path $path');
    }
  }
}

FakeApi fakeApi({
  int concepts = 0,
  bool failGenerate = false,
  int? failExercisesAt,
  int? noExercisesAt,
  int? mediaFrom,
}) =>
    FakeApi._(concepts, failGenerate, failExercisesAt, noExercisesAt, mediaFrom);

/// Puts [api] behind `LearnService.post` (restore it after the test) and asks for a pack's cards
/// the way the controller does, without filters.
PackRequest requestFor(FakeApi api) {
  LearnService.post = api._post;
  return ({required String cardMode, required int maxN}) => LearnService.getNewCards(
        userId: 1,
        language: 'fr',
        cardMode: cardMode,
        maxN: maxN,
      );
}

/// A lesson of [userId] with one answer, as the outbox keeps it.
PendingLesson pendingLesson({required int userId, String? id, Duration age = Duration.zero}) => PendingLesson(
      id: id ?? 'lesson-$userId',
      userId: userId,
      kind: 'new',
      exercises: const [
        {'lemma_id': 51, 'script_id': 1, 'exercise_type': 'swipe', 'result': 'success'},
      ],
      savedAt: DateTime.now().subtract(age),
    );
