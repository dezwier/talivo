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

Offset _ellipsePoint(Offset center, double rx, double ry, double theta) {
  return Offset(
    center.dx + rx * math.cos(theta),
    center.dy + ry * math.sin(theta),
  );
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

void _sampleGooseSpiral({
  required Offset center,
  required double rxMax,
  required double ryMax,
  required double radialPitch,
  required List<Offset> dense,
  required List<double> cumulative,
}) {
  const theta0 = math.pi;
  final k = radialPitch / (2 * math.pi);
  var theta = theta0;
  var scale = 1.0;
  dense.add(_ellipsePoint(center, rxMax, ryMax, theta0));
  const ds = 0.65;
  const maxSamples = 40000;
  while (dense.length < maxSamples && scale > 0.002) {
    final radius = math.max((rxMax + ryMax) / 2 * scale, 4.0);
    theta += ds / radius;
    scale = (1 - k * (theta - theta0) / rxMax).clamp(0.0, 1.0);
    _appendSample(
      dense,
      cumulative,
      _ellipsePoint(center, rxMax * scale, ryMax * scale, theta),
    );
  }
  if ((dense.last - center).distance > 0.5) {
    _appendSample(dense, cumulative, center);
  }
}

double _ellipseScale(Offset point, Offset center, double rxMax, double ryMax) {
  final dx = (point.dx - center.dx) / math.max(rxMax, 1e-6);
  final dy = (point.dy - center.dy) / math.max(ryMax, 1e-6);
  return math.sqrt(dx * dx + dy * dy);
}

double _sMaxMatchingCenterGap({
  required int articles,
  required List<Offset> dense,
  required List<double> cumulative,
  required Offset center,
  required double rxMax,
  required double ryMax,
}) {
  if (articles <= 1 || cumulative.isEmpty) return 0;
  final shortAxis = math.min(rxMax, ryMax);
  var lo = 0.0;
  var hi = cumulative.last;
  for (var n = 0; n < 24; n++) {
    final mid = (lo + hi) / 2;
    final gap = mid / (articles - 1);
    final point = _pointAtArc(dense, cumulative, mid);
    final clearance = _ellipseScale(point, center, rxMax, ryMax) * shortAxis;
    if (clearance > gap) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return (lo + hi) / 2;
}

List<Offset> _pathWithCenterInbound({
  required List<Offset> dense,
  required List<double> cumulative,
  required double sMax,
  required Offset center,
  required double rxMax,
  required double ryMax,
}) {
  final path = <Offset>[];
  for (int i = 0; i < dense.length; i++) {
    if (cumulative[i] > sMax) break;
    path.add(dense[i]);
  }
  final from = _pointAtArc(dense, cumulative, sMax);
  if (path.isEmpty || (path.last - from).distance > 0.8) {
    path.add(from);
  }
  final startScale = _ellipseScale(from, center, rxMax, ryMax);
  var theta = math.atan2(
    (from.dy - center.dy) / math.max(ryMax, 1e-6),
    (from.dx - center.dx) / math.max(rxMax, 1e-6),
  );
  const inboundSamples = 28;
  const inboundDelta = 1.05;
  for (int j = 1; j <= inboundSamples; j++) {
    final t = j / inboundSamples;
    theta += inboundDelta / inboundSamples;
    final scale = startScale * (1 - t);
    path.add(_ellipsePoint(center, rxMax * scale, ryMax * scale, theta));
  }
  if ((path.last - center).distance > 0.5) {
    path.add(center);
  }
  return path;
}

/// Game-of-goose elliptical spiral: start outside, wind inward.
/// Board size grows with √n; more steps also get a slightly taller oval.
/// The next-level token sits one regular step after the last numbered one.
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
  const maxAspect = 1.2;
  final aspect = (0.86 + (count - 8) * 0.007).clamp(0.86, 1.02);
  final maxRx = math.max(spacing * 2, width / 2 - pad);
  final total = count + 1;
  final articles = total - 1;
  var rxMax = math.min(
    maxRx,
    math.max(
      spacing * 1.6,
      math.sqrt((total - 1) * spacing * spacing / (math.pi * aspect)),
    ),
  );
  var ryMax = rxMax * aspect;
  if (rxMax >= maxRx - 0.5) {
    final ryForLength =
        0.7 * (total - 1) * spacing * spacing / (math.pi * rxMax);
    ryMax = math.max(ryMax, math.min(rxMax * maxAspect, ryForLength));
  }

  late List<Offset> dense;
  late List<double> cumulative;
  late Offset center;
  late double height;
  var steps = <Offset>[];
  var path = <Offset>[];

  for (var attempt = 0; attempt < 24; attempt++) {
    height = 2 * ryMax + pad * 2;
    center = Offset(width / 2, height / 2);
    final radialPitch = spacing / math.min(1.0, ryMax / rxMax);
    dense = <Offset>[];
    cumulative = <double>[0];
    _sampleGooseSpiral(
      center: center,
      rxMax: rxMax,
      ryMax: ryMax,
      radialPitch: radialPitch,
      dense: dense,
      cumulative: cumulative,
    );

    if (cumulative.isEmpty || cumulative.last <= 0) break;

    final sMax = articles <= 1
        ? 0.0
        : _sMaxMatchingCenterGap(
            articles: articles,
            dense: dense,
            cumulative: cumulative,
            center: center,
            rxMax: rxMax,
            ryMax: ryMax,
          );
    steps = [
      for (int i = 0; i < articles; i++)
        _pointAtArc(
          dense,
          cumulative,
          articles <= 1 ? 0.0 : sMax * i / (articles - 1),
        ),
      center,
    ];
    path = _pathWithCenterInbound(
      dense: dense,
      cumulative: cumulative,
      sMax: sMax,
      center: center,
      rxMax: rxMax,
      ryMax: ryMax,
    );

    if (steps.length == total && !_stepsOverlap(steps, spacing - 0.01)) {
      break;
    }
    if (rxMax < maxRx - 0.5) {
      rxMax = math.min(maxRx, rxMax * 1.08);
      ryMax = math.max(ryMax, rxMax * aspect);
    } else if (ryMax < rxMax * maxAspect - 0.5) {
      ryMax = math.min(rxMax * maxAspect, ryMax + 12);
    } else {
      break;
    }
  }

  return CourseGooseTrack(
    size: Size(width, height),
    path: path,
    steps: steps,
    center: center,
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
