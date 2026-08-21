import 'dart:math' as math;
import 'dart:ui';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

const kCourseCefrOrder = <String>['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

const kCourseMaxCategorySteps = 7;
const kCourseCategoryOrder = <String>[
  'introduction',
  'orthography',
  'phonology',
  'morphology',
  'syntax',
  'lexicon semantics',
  'discourse',
  'pragmatics',
];

const kCourseGooseMaxViewportHeight = 560.0;
const kCourseGooseStepSize = 56.0;
const kCourseGooseCurrentStepSize = 68.0;
const kCourseGooseBoardPad = kCourseGooseCurrentStepSize / 2 + 6;
const kCourseGooseMinStepSeparation = 108.0;
const kCourseGooseLabelBelow = 28.0;
const kCourseGooseBottomClearance = kCourseGooseLabelBelow + 8;
const kCourseGooseContinueTuck = 16.0;

const Color kCourseGooseDoneGreen = Color(0xFF6B8E5A);
const Color kCourseGooseDoneGreenSoft = Color(0xFF97B68A);
const Color kCourseGooseDoneGreenDeep = Color(0xFF4D7D50);
const Color kCourseGooseCurrentGold = Color.fromARGB(255, 223, 175, 17);
const Color kCourseGooseCurrentGoldDeep = Color(0xFFB8860B);
const Color kCourseGooseStarGold = Color(0xFFFFCA28);
const Color kCourseGoosePathGreen = Color(0xFF97B68A);
const Color kCourseGoosePathGrey = Color(0xFFB4B8B2);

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

class CourseCategoryStep {
  const CourseCategoryStep({
    required this.categoryKey,
    required this.items,
  });

  final String categoryKey;
  final List<GrammarCatalogFeature> items;

  bool get isComplete =>
      items.isNotEmpty && items.every((f) => f.articleRead);

  GrammarCatalogFeature get openFeature {
    for (final f in items) {
      if (!f.articleRead) return f;
    }
    return items.first;
  }

  bool containsFeatureId(int? id) {
    if (id == null) return false;
    for (final f in items) {
      if (f.id == id) return true;
    }
    return false;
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

String courseCategoryKeyForFeature(GrammarCatalogFeature feature) {
  return grammarCatalogNormalizeCategory(
    grammarCatalogCategoryFromFeatureName(feature.name),
  );
}

List<CourseCategoryStep> buildCourseCategorySteps(
  List<GrammarCatalogFeature> features,
) {
  final map = <String, List<GrammarCatalogFeature>>{};
  final seen = <String>[];
  for (final feature in features) {
    final key = courseCategoryKeyForFeature(feature);
    if (key.isEmpty) continue;
    final bucket = map.putIfAbsent(key, () {
      seen.add(key);
      return <GrammarCatalogFeature>[];
    });
    bucket.add(feature);
  }

  final orderIndex = <String, int>{
    for (int i = 0; i < kCourseCategoryOrder.length; i++)
      kCourseCategoryOrder[i]: i,
  };
  seen.sort((a, b) {
    final aIndex = orderIndex[a] ?? 999;
    final bIndex = orderIndex[b] ?? 999;
    if (aIndex != bIndex) return aIndex.compareTo(bIndex);
    return a.compareTo(b);
  });

  var steps = [
    for (final key in seen)
      CourseCategoryStep(
        categoryKey: key,
        items: courseFeaturesSortedForLevel(map[key]!),
      ),
  ];

  if (steps.length > kCourseMaxCategorySteps) {
    final head = steps.sublist(0, kCourseMaxCategorySteps - 1);
    final tail = steps.sublist(kCourseMaxCategorySteps - 1);
    final mergedItems = <GrammarCatalogFeature>[
      for (final step in tail) ...step.items,
    ];
    steps = [
      ...head,
      CourseCategoryStep(
        categoryKey: tail.first.categoryKey,
        items: courseFeaturesSortedForLevel(mergedItems),
      ),
    ];
  }
  return steps;
}

String? courseCurrentCategoryKey(List<CourseCategoryStep> steps) {
  for (final step in steps) {
    if (!step.isComplete) return step.categoryKey;
  }
  return null;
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

void _appendSample(
  List<Offset> dense,
  List<double> cumulative,
  Offset point,
) {
  final prev = dense.last;
  dense.add(point);
  cumulative.add(cumulative.last + (point - prev).distance);
}

Offset _cubicPoint(Offset a, Offset c1, Offset c2, Offset b, double t) {
  final u = 1 - t;
  final uu = u * u;
  final tt = t * t;
  return Offset(
    uu * u * a.dx + 3 * uu * t * c1.dx + 3 * u * tt * c2.dx + tt * t * b.dx,
    uu * u * a.dy + 3 * uu * t * c1.dy + 3 * u * tt * c2.dy + tt * t * b.dy,
  );
}

/// One C per hop: leave going down, bulge outward, arrive from above.
void _sampleCPath({
  required List<Offset> nodes,
  required double minX,
  required double maxX,
  required List<Offset> dense,
  required List<double> cumulative,
}) {
  dense.add(nodes.first);
  for (int i = 0; i < nodes.length - 1; i++) {
    final a = nodes[i];
    final b = nodes[i + 1];
    final drop = b.dy - a.dy;
    final span = b.dx - a.dx;
    final curl = span.abs() * 0.42;
    final goingRight = span >= 0;
    final cp1 = Offset(
      (a.dx + (goingRight ? -curl : curl)).clamp(minX, maxX),
      a.dy + drop * 0.9,
    );
    final cp2 = Offset(
      (b.dx + (goingRight ? curl : -curl)).clamp(minX, maxX),
      b.dy - drop * 0.9,
    );
    const samples = 36;
    for (int s = 1; s <= samples; s++) {
      _appendSample(dense, cumulative, _cubicPoint(a, cp1, cp2, b, s / samples));
    }
  }
}

/// One descending ribbon of C-curves. Steps alternate left/right on that path.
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
  final trackLeft = pad;
  final trackRight = math.max(trackLeft + spacing, width - pad);
  final cx = (trackLeft + trackRight) / 2;
  final nodeAmp = (trackRight - trackLeft) / 2 * 0.78;
  final drop = math.max(
    kCourseGooseStepSize + 16 + kCourseGooseLabelBelow,
    spacing * 0.72,
  );
  final height = math.max(0.0, (count - 1) * drop);

  final steps = [
    for (int i = 0; i < count; i++)
      Offset(
        cx - nodeAmp * (i.isEven ? 1.0 : -1.0),
        pad + height * i / math.max(1, count - 1),
      ),
  ];

  final dense = <Offset>[];
  final cumulative = <double>[0];
  _sampleCPath(
    nodes: steps,
    minX: 8,
    maxX: math.max(9, width - 8),
    dense: dense,
    cumulative: cumulative,
  );

  return CourseGooseTrack(
    size: Size(
      width,
      pad * 2 + height + kCourseGooseBottomClearance,
    ),
    path: dense,
    steps: steps,
    center: Offset(cx, pad + height / 2),
  );
}
