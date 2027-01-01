import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/symbols/data/handwriting_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';
import 'package:archipelago/src/features/symbols/presentation/controllers/symbol_lesson_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../course/course_fakes.dart' show mockAudioPlayerChannels;
import 'symbol_fixtures.dart';

void main() {
  final send = LessonService.send;
  final reader = MlKitHandwritingReader.instance;
  late AuthProvider auth;
  late SymbolLessonController lesson;
  late List<({Set<String> learned, Set<String> reviewed})> told;

  setUp(() {
    mockAudioPlayerChannels();
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugReset();
    LessonService.send = (_) async {};
    MlKitHandwritingReader.instance = FakeReader(null);
    auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 7,
        username: 'tester',
        email: 'tester@example.com',
        langNative: 'en',
        langLearning: 'jp',
        createdAt: '2026-01-01T00:00:00Z',
      ));
    told = [];
    lesson = SymbolLessonController(auth: auth)
      ..onAnswersKept = ({required learned, required reviewed}) async {
        told.add((learned: learned, reviewed: reviewed));
      };
  });
  tearDown(() {
    LessonService.send = send;
    MlKitHandwritingReader.instance = reader;
    lesson.dispose();
    auth.dispose();
  });

  void start(SymbolLessonKind kind, SymbolBoard board) => expect(
        lesson.start(kind, nativeLanguage: 'en', board: board, counts: SymbolLessonCounts.of(board)),
        isTrue,
      );

  void answerAll() {
    for (final exercise in lesson.exercises) {
      lesson.completeExerciseTracking(exercise, ExerciseOutcome.succeeded);
    }
  }

  test('a finished New lesson tells its symbols as learned, once', () async {
    start(SymbolLessonKind.learn, board());
    answerAll();
    final answered = {for (final answer in lesson.symbolAnswers) answer.symbolKey};
    expect(answered, isNotEmpty);
    lesson.finish();
    await lesson.recorded;
    lesson.closeReport();
    expect(told, hasLength(1));
    expect(told.single.learned, answered);
    expect(told.single.reviewed, isEmpty);
  });

  test('a Review tells them as reviewed; a Practice tells nothing', () async {
    start(SymbolLessonKind.practice, board(learned: {'hiragana.a', 'hiragana.i'}));
    answerAll();
    lesson.finish();
    await lesson.recorded;
    lesson.closeReport();
    expect(told, isEmpty);

    start(SymbolLessonKind.review, board(learned: {'hiragana.a', 'hiragana.i'}, due: {'hiragana.a'}));
    answerAll();
    lesson.finish();
    expect(told, hasLength(1));
    expect(told.single.learned, isEmpty);
    expect(told.single.reviewed, {'hiragana.a'});
  });

  test('left with Save and abandoned: what was answered; without Save or answers: nothing', () async {
    void answerFirst() => lesson.completeExerciseTracking(lesson.exercises.first, ExerciseOutcome.succeeded);

    start(SymbolLessonKind.learn, board());
    answerFirst();
    await lesson.leave(save: false);
    start(SymbolLessonKind.learn, board());
    lesson.abandon();
    expect(told, isEmpty);

    start(SymbolLessonKind.learn, board());
    answerFirst();
    await lesson.leave(save: true);
    start(SymbolLessonKind.learn, board());
    answerFirst();
    lesson.abandon();
    expect([for (final one in told) one.learned], [
      {'hiragana.a'},
      {'hiragana.a'},
    ]);
  });
}
