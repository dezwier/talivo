import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/learn/domain/path_window.dart';

/// What the Course hub's path strip shows: stops of one level around the current stop.
class CourseStripWindow {
  const CourseStripWindow({required this.cefr, required this.window});

  /// The level shown: the level of [CoursePath.reached].
  final String cefr;
  final PathWindow<CourseStop> window;
}

/// The current stop with two stops on each side, in its level; once every made card is done, the
/// last done stops of the level reached (never the coming-soon stops after them). Null when no
/// stop has a made card.
CourseStripWindow? courseStripWindow(CoursePath path) {
  final reached = path.reached;
  if (reached == null) return null;
  final stops = path.stopsOf(reached.cefr);
  final at = stops.indexWhere((stop) => stop.key == reached.key);
  return CourseStripWindow(
    cefr: reached.cefr,
    window: pathWindowOf(stops, here: path.current == null ? null : at, doneThrough: at),
  );
}
