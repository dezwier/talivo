import 'dart:math' as math;
import 'dart:ui';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

const kCourseCefrOrder = <String>['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

const kCourseGooseMaxViewportHeight = 400.0;
const kCourseGooseStepSize = 34.0;
const kCourseGooseCurrentStepSize = 40.0;
const kCourseGooseBoardPad = kCourseGooseCurrentStepSize / 2 + 8;
const kCourseGooseCenterStepSize = kCourseGooseStepSize;
const kCourseGooseMinStepSeparation = kCourseGooseStepSize + 10;

const Color kCourseGooseReadSage = Color(0xFF6B8E5A);
const Color kCourseGooseCurrentGold = Color.fromARGB(255, 223, 175, 17);

class CourseCefrLevel {
  const CourseCefrLevel({
    required this.cefr,
    required this.items,
  });

  final String cefr;
  final List<GrammarCatalogFeature> items;

  int get readCount => items.where((f) => f.articleRead).length;

  int get totalCount => items.length;

  bool get isComplete => items.isNotEmpty && readCount >= totalCount;

  GrammarCatalogFeature? get nextUnread {
    for (final f in items) {
      if (!f.articleRead) return f;
    }
    return null;
  }
}

class CourseUnlockHint {
  const CourseUnlockHint({
    required this.level,
    required this.nextLevel,
  });

  final String level;
  final String nextLevel;
}

String courseNormalizeCefr(String cefr) => cefr.trim().toUpperCase();

int courseCefrOrderIndex(String cefr) {
  final normalized = courseNormalizeCefr(cefr);
  final index = kCourseCefrOrder.indexOf(normalized);
  if (index >= 0) return index;
  return 1000 + (normalized.isEmpty ? 0 : normalized.codeUnitAt(0));
}

List<GrammarCatalogFeature> courseFeaturesSortedForLevel(
  List<GrammarCatalogFeature> features,
) {
  final copy = List<GrammarCatalogFeature>.of(features);
  copy.sort((a, b) {
    final aStep = a.step;
    final bStep = b.step;
    if (aStep != null && bStep != null && aStep != bStep) {
      return aStep.compareTo(bStep);
    }
    if (aStep != null && bStep == null) return -1;
    if (aStep == null && bStep != null) return 1;
    return a.id.compareTo(b.id);
  });
  return copy;
}

List<CourseCefrLevel> buildCourseCefrLevels(
  List<GrammarCatalogFeature> features,
) {
  final map = <String, List<GrammarCatalogFeature>>{};
  for (final feature in features) {
    final key = courseNormalizeCefr(feature.cefr);
    if (key.isEmpty) continue;
    map.putIfAbsent(key, () => <GrammarCatalogFeature>[]).add(feature);
  }
  final keys = map.keys.toList()
    ..sort((a, b) {
      final aIndex = courseCefrOrderIndex(a);
      final bIndex = courseCefrOrderIndex(b);
      if (aIndex != bIndex) return aIndex.compareTo(bIndex);
      return a.compareTo(b);
    });
  return [
    for (final key in keys)
      CourseCefrLevel(
        cefr: key,
        items: courseFeaturesSortedForLevel(map[key]!),
      ),
  ];
}

bool courseCefrLevelUnlocked(
  String cefr,
  List<CourseCefrLevel> levels,
) {
  final targetIndex = courseCefrOrderIndex(cefr);
  for (final level in levels) {
    if (courseCefrOrderIndex(level.cefr) >= targetIndex) continue;
    if (!level.isComplete) return false;
  }
  return true;
}

String? courseCurrentCefr(List<CourseCefrLevel> levels) {
  if (levels.isEmpty) return null;
  for (final level in levels) {
    if (!level.isComplete) return level.cefr;
  }
  return levels.last.cefr;
}

CourseUnlockHint? courseUnlockHint(
  String tappedCefr,
  List<CourseCefrLevel> levels,
) {
  if (courseCefrLevelUnlocked(tappedCefr, levels)) return null;
  CourseCefrLevel? firstIncomplete;
  final targetIndex = courseCefrOrderIndex(tappedCefr);
  for (final level in levels) {
    if (courseCefrOrderIndex(level.cefr) >= targetIndex) break;
    if (!level.isComplete) {
      firstIncomplete = level;
      break;
    }
  }
  if (firstIncomplete == null) return null;
  final index = levels.indexOf(firstIncomplete);
  final next = index + 1 < levels.length ? levels[index + 1] : null;
  return CourseUnlockHint(
    level: firstIncomplete.cefr,
    nextLevel: next?.cefr ?? courseNormalizeCefr(tappedCefr),
  );
}

String? courseNextCefr(String cefr) {
  final index = kCourseCefrOrder.indexOf(courseNormalizeCefr(cefr));
  if (index < 0 || index + 1 >= kCourseCefrOrder.length) return null;
  return kCourseCefrOrder[index + 1];
}

class CourseGooseTrack {
  const CourseGooseTrack({
    required this.size,
    required this.path,
    required this.steps,
    required this.center,
  });

  final Size size;
  final List<Offset> path;
  final List<Offset> steps;
  final Offset center;
}

Offset _pointAtArc(List<Offset> points, List<double> cumulative, double s) {
  if (points.isEmpty) return Offset.zero;
  if (s <= 0) return points.first;
  if (s >= cumulative.last) return points.last;
  var i = 1;
  while (i < cumulative.length && cumulative[i] < s) {
    i++;
  }
  final s0 = cumulative[i - 1];
  final s1 = cumulative[i];
  final t = (s1 - s0) < 1e-9 ? 0.0 : (s - s0) / (s1 - s0);
  return Offset.lerp(points[i - 1], points[i], t)!;
}

void _appendSample(
  List<Offset> dense,
  List<double> cumulative,
  Offset point,
) {
  final prev = dense.last;
  dense.add(point);
  cumulative.add(cumulative.last + (point - prev).distance);
}

bool _stepsOverlap(List<Offset> steps, double minSep) {
  for (int i = 0; i < steps.length; i++) {
    for (int j = i + 1; j < steps.length; j++) {
      if ((steps[i] - steps[j]).distance < minSep) return true;
    }
  }
  return false;
}

void _appendWaveSpan({
  required List<Offset> dense,
  required List<double> cumulative,
  required Offset end,
  required double waveAmp,
}) {
  final start = dense.last;
  final len = (end - start).distance;
  final samples = math.max(8, (len / 0.7).ceil());
  for (int i = 1; i <= samples; i++) {
    final t = i / samples;
    final along = Offset.lerp(start, end, t)!;
    final bow = 16 * t * t * (1 - t) * (1 - t);
    _appendSample(
      dense,
      cumulative,
      Offset(along.dx, along.dy + waveAmp * bow),
    );
  }
}

void _appendArc({
  required List<Offset> dense,
  required List<double> cumulative,
  required double cx,
  required double cy,
  required double radiusX,
  required double radiusY,
  required double startAngle,
  required double endAngle,
  bool clockwise = false,
}) {
  var delta = endAngle - startAngle;
  if (clockwise && delta > 0) delta -= 2 * math.pi;
  if (!clockwise && delta < 0) delta += 2 * math.pi;
  final arcLen = ((radiusX + radiusY) / 2) * delta.abs();
  final samples = math.max(12, (arcLen / 0.7).ceil());
  for (int i = 1; i <= samples; i++) {
    final angle = startAngle + delta * i / samples;
    _appendSample(
      dense,
      cumulative,
      Offset(
        cx + radiusX * math.cos(angle),
        cy + radiusY * math.sin(angle),
      ),
    );
  }
}

void _sampleGooseWave({
  required double cx,
  required double amplitude,
  required double y0,
  required int rows,
  required double turnRadius,
  required double rowPitch,
  required double waveAmp,
  required List<Offset> dense,
  required List<double> cumulative,
}) {
  final r = turnRadius;
  final left = cx - amplitude + r;
  final right = cx + amplitude - r;
  dense.add(Offset(left, y0));
  for (int row = 0; row < rows; row++) {
    final y = y0 + row * rowPitch;
    final goingRight = row.isEven;
    final xEnd = goingRight ? right : left;
    _appendWaveSpan(
      dense: dense,
      cumulative: cumulative,
      end: Offset(xEnd, y),
      waveAmp: waveAmp,
    );
    if (row == rows - 1) break;
    final capCx = xEnd;
    final capCy = y + rowPitch / 2;
    _appendArc(
      dense: dense,
      cumulative: cumulative,
      cx: capCx,
      cy: capCy,
      radiusX: r,
      radiusY: rowPitch / 2,
      startAngle: -math.pi / 2,
      endAngle: math.pi / 2,
      clockwise: !goingRight,
    );
  }
}

/// Smooth left–right wave: start top-left, go right, then a rounded turn
/// down and left, down and right, and so on. The next-level token is the
/// last step on the same path.
CourseGooseTrack courseGooseTrack({
  required int count,
  required double width,
}) {
  if (count <= 0 || width <= 0) {
    return CourseGooseTrack(
      size: Size(width < 0 ? 0 : width, 0),
      path: const [],
      steps: const [],
      center: Offset.zero,
    );
  }

  const pad = kCourseGooseBoardPad;
  const spacing = kCourseGooseMinStepSeparation;
  final total = count + 1;
  final needed = (total - 1) * spacing;
  final turnRadius = spacing * 0.55;
  final rowPitch = spacing * 1.45;
  final waveAmp = 12.0;
  final amplitude = math.max(spacing, width / 2 - pad);
  final cx = width / 2;
  final y0 = pad;
  final span = math.max(
    spacing,
    2 * (amplitude - turnRadius) + math.pi * (rowPitch / 2),
  );
  var rows = math.max(1, (needed / span).ceil());

  late List<Offset> dense;
  late List<double> cumulative;
  late double height;
  var steps = <Offset>[];

  for (var attempt = 0; attempt < 16; attempt++) {
    height = pad * 2 + (rows - 1) * rowPitch;
    dense = <Offset>[];
    cumulative = <double>[0];
    _sampleGooseWave(
      cx: cx,
      amplitude: amplitude,
      y0: y0,
      rows: rows,
      turnRadius: turnRadius,
      rowPitch: rowPitch,
      waveAmp: waveAmp,
      dense: dense,
      cumulative: cumulative,
    );

    if (cumulative.isEmpty || cumulative.last <= 0) break;

    final length = cumulative.last;
    if (length < needed && attempt < 15) {
      rows += 1;
      continue;
    }

    steps = [
      for (int i = 0; i < total; i++)
        _pointAtArc(dense, cumulative, length * i / (total - 1)),
    ];
    if (steps.length == total && !_stepsOverlap(steps, spacing - 0.01)) {
      break;
    }
    rows += 1;
  }

  return CourseGooseTrack(
    size: Size(width, math.max(height, pad * 2 + rowPitch)),
    path: dense,
    steps: steps,
    center: Offset(cx, height / 2),
  );
}

List<String> courseLegendCategories(List<GrammarCatalogFeature> features) {
  final seen = <String>{};
  final out = <String>[];
  for (final feature in features) {
    final category = grammarCatalogCategoryFromFeatureName(feature.name);
    final key = category.trim().toLowerCase();
    if (key.isEmpty || !seen.add(key)) continue;
    out.add(category);
  }
  return out;
}
