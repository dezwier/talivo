import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_reset_signal.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';

/// Starts the learner's Course of a language pair over (with [startNew] in its newer version):
/// their progress goes, the board and cards kept on the device too, answers still waiting there for
/// the old board's cards are dropped so they cannot bring it back, and [signal] tells the Course tab
/// to load its board again.
/// Throws when the server did not do it; everything is kept then.
Future<void> restartCourse({
  required CourseService service,
  required int userId,
  required String native,
  required String learning,
  bool startNew = false,
  CourseResetSignal? signal,
}) async {
  final board = (await service.board(nativeLanguage: native, learningLanguage: learning)).value;
  await service.resetProgress(nativeLanguage: native, learningLanguage: learning, startNew: startNew);
  await service.forgetKept(userId: userId, nativeLanguage: native, learningLanguage: learning);
  await LessonOutboxStore.dropTheoryAnswers(
    userId: userId,
    cardIds: {for (final step in board.steps) step.id},
  );
  (signal ?? CourseResetSignal.instance).fire(userId: userId, nativeLanguage: native, learningLanguage: learning);
}
