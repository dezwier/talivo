import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/learn/domain/path_window.dart';

/// What the Course hub's path strip shows: stops of one level around the current stop.
class CourseStripWindow {
  const CourseStripWindow({required this.cefr, required this.window});

  /// The level shown: the current stop's, or the last level once the course is done.
  final String cefr;
  final PathWindow<CourseStop> window;
}

/// The current stop with two stops on each side, in its level; once the course is done, the last
/// level's last stops. Null when no level has a stop.
CourseStripWindow? courseStripWindow(CoursePath path, List<CourseLevel> levels) {
  final current = path.current;
  if (current != null) {
    final stops = path.stopsOf(current.cefr);
    return CourseStripWindow(
      cefr: current.cefr,
      window: pathWindowOf(stops, here: stops.indexWhere((stop) => stop.key == current.key)),
    );
  }
  for (final level in levels.reversed) {
    final stops = path.stopsOf(level.cefr);
    if (stops.isNotEmpty) return CourseStripWindow(cefr: level.cefr, window: pathWindowOf(stops, here: null));
  }
  return null;
}
