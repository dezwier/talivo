import 'package:archipelago/src/features/course/domain/course_cefr.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

export 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';

const kCourseMaxCategorySteps = 7;

/// Typical category steps shown on an empty-catalog path placeholder.
const kCoursePlaceholderCategories = <String>[
  'phonology',
  'orthography',
  'morphology',
  'syntax',
  'lexicon_semantics',
  'pragmatics',
  'discourse',
];

class CourseCefrLevel {
  const CourseCefrLevel({
    required this.cefr,
    required this.items,
    this.completedPracticeKeys = const {},
  });

  final String cefr;
  final List<GrammarCatalogFeature> items;
  final Set<String> completedPracticeKeys;

  int get readCount => items.where((f) => f.articleRead).length;

  int get totalCount => items.length;

  /// Articles and path practice steps must all be done before the level is complete.
  bool get isComplete {
    if (items.isEmpty || readCount < totalCount) return false;
    final steps = buildCoursePathSteps(
      items,
      cefr: cefr,
      completedPracticeKeys: completedPracticeKeys,
    );
    return steps.every((step) => step.isComplete);
  }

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
    this.isPractice = false,
    this.practiceComplete = false,
  });

  final String categoryKey;
  final List<GrammarCatalogFeature> items;
  final bool isPractice;
  final bool practiceComplete;

  /// Practice is complete only after its own session is finished — never
  /// because the preceding articles are already read.
  bool get isComplete {
    if (isPractice || courseCategoryKeyIsPractice(categoryKey)) {
      return practiceComplete;
    }
    return items.isNotEmpty && items.every((f) => f.articleRead);
  }

  GrammarCatalogFeature get openFeature {
    for (final f in items) {
      if (!f.articleRead) return f;
    }
    return items.first;
  }

  bool containsFeatureId(int? id) {
    if (isPractice || id == null) return false;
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
  List<GrammarCatalogFeature> features, {
  Set<String> completedPracticeKeys = const {},
}) {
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
        completedPracticeKeys: completedPracticeKeys,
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

/// First unread article along the CEFR path, including later levels.
GrammarCatalogFeature? courseNextUnreadFeature(List<CourseCefrLevel> levels) {
  for (final level in levels) {
    final next = level.nextUnread;
    if (next != null) return next;
  }
  return null;
}

/// Next article or path-practice step the learner should open.
class CourseNextPathAction {
  const CourseNextPathAction({
    required this.cefr,
    required this.readCount,
    required this.totalCount,
    required this.lessonNumber,
    required this.isPractice,
    required this.isComplete,
    this.feature,
    this.practiceStep,
  });

  final String cefr;
  final int readCount;
  final int totalCount;
  final int lessonNumber;
  final bool isPractice;
  final bool isComplete;
  final GrammarCatalogFeature? feature;
  final CourseCategoryStep? practiceStep;

  double get progress {
    if (isComplete || totalCount <= 0) {
      return isComplete ? 1 : 0;
    }
    return readCount / totalCount;
  }
}

CourseNextPathAction? courseNextPathAction(List<CourseCefrLevel> levels) {
  if (levels.isEmpty) return null;
  for (final level in levels) {
    final steps = buildCoursePathSteps(
      level.items,
      cefr: level.cefr,
      completedPracticeKeys: level.completedPracticeKeys,
    );
    for (final step in steps) {
      if (step.isComplete) continue;
      final feature = step.isPractice ? null : step.openFeature;
      return CourseNextPathAction(
        cefr: level.cefr,
        readCount: level.readCount,
        totalCount: level.totalCount,
        lessonNumber: _courseLessonNumber(level, step),
        isPractice: step.isPractice,
        isComplete: false,
        feature: feature,
        practiceStep: step.isPractice ? step : null,
      );
    }
  }
  final last = levels.last;
  return CourseNextPathAction(
    cefr: last.cefr,
    readCount: last.totalCount,
    totalCount: last.totalCount,
    lessonNumber: last.totalCount <= 0 ? 1 : last.totalCount,
    isPractice: false,
    isComplete: true,
    feature: last.items.isEmpty ? null : last.items.last,
  );
}

int _courseLessonNumber(CourseCefrLevel level, CourseCategoryStep step) {
  final feature = step.openFeature;
  final index = level.items.indexWhere((item) => item.id == feature.id);
  return index < 0 ? 1 : index + 1;
}

int courseUnreadArticleCount(List<CourseCefrLevel> levels) {
  var count = 0;
  for (final level in levels) {
    count += level.totalCount - level.readCount;
  }
  return count;
}

int courseReadArticleCount(List<CourseCefrLevel> levels) {
  var count = 0;
  for (final level in levels) {
    count += level.readCount;
  }
  return count;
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

int _featureStepRank(GrammarCatalogFeature feature) => feature.step ?? 1 << 30;

int _categoryStepRank(List<GrammarCatalogFeature> items) {
  var rank = 1 << 30;
  for (final feature in items) {
    final next = _featureStepRank(feature);
    if (next < rank) rank = next;
  }
  return rank;
}

List<CourseCategoryStep> buildCourseCategorySteps(
  List<GrammarCatalogFeature> features,
) {
  final map = <String, List<GrammarCatalogFeature>>{};
  for (final feature in features) {
    final key = courseCategoryKeyForFeature(feature);
    if (key.isEmpty) continue;
    map.putIfAbsent(key, () => <GrammarCatalogFeature>[]).add(feature);
  }

  final keys = map.keys.toList()
    ..sort((a, b) {
      final aItems = map[a]!;
      final bItems = map[b]!;
      final aRank = _categoryStepRank(aItems);
      final bRank = _categoryStepRank(bItems);
      if (aRank != bRank) return aRank.compareTo(bRank);
      final aId = courseFeaturesSortedForLevel(aItems).first.id;
      final bId = courseFeaturesSortedForLevel(bItems).first.id;
      if (aId != bId) return aId.compareTo(bId);
      return a.compareTo(b);
    });

  var steps = [
    for (final key in keys)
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

const kCoursePracticeQuizSampleSize = 10;

String coursePracticeCategoryKey(String cefr, int index) {
  return 'practice-${courseNormalizeCefr(cefr)}-$index';
}

/// Hub review practice stays hidden until the first A1 path practice is done.
bool courseHubPracticeUnlocked(Set<String> completedPracticeKeys) {
  return completedPracticeKeys.contains(
    coursePracticeCategoryKey(kCourseCefrOrder.first, 0),
  );
}

bool courseCategoryKeyIsPractice(String categoryKey) {
  return categoryKey.trim().toLowerCase().startsWith('practice');
}

/// Article-run lengths before each practice. Always ends with a practice after
/// at least two articles when possible; a leftover article is folded into the
/// last run so the path never has a single article between practices.
List<int> coursePracticeArticleGroupSizes(int articleCount) {
  if (articleCount <= 0) return const [];
  final groups = <int>[];
  var remaining = articleCount;
  while (remaining > 0) {
    if (remaining == 1) {
      if (groups.isEmpty) {
        groups.add(1);
      } else {
        groups[groups.length - 1] += 1;
      }
      remaining = 0;
    } else if (remaining == 3) {
      groups.add(3);
      remaining = 0;
    } else {
      groups.add(2);
      remaining -= 2;
    }
  }
  return groups;
}

List<CourseCategoryStep> insertCoursePracticeSteps(
  List<CourseCategoryStep> articleSteps, {
  required String cefr,
  Set<String> completedPracticeKeys = const {},
}) {
  final articleOnly = [
    for (final step in articleSteps)
      if (!step.isPractice) step,
  ];
  if (articleOnly.isEmpty) return articleOnly;

  final sizes = coursePracticeArticleGroupSizes(articleOnly.length);
  final out = <CourseCategoryStep>[];
  var offset = 0;
  var practiceIndex = 0;
  for (final size in sizes) {
    final chunk = articleOnly.sublist(offset, offset + size);
    offset += size;
    out.addAll(chunk);
    final sourceItems = [
      for (final step in chunk) ...step.items,
    ];
    final key = coursePracticeCategoryKey(cefr, practiceIndex);
    practiceIndex += 1;
    out.add(
      CourseCategoryStep(
        categoryKey: key,
        items: sourceItems,
        isPractice: true,
        practiceComplete: completedPracticeKeys.contains(key),
      ),
    );
  }
  return out;
}

List<CourseCategoryStep> buildCoursePathSteps(
  List<GrammarCatalogFeature> features, {
  required String cefr,
  Set<String> completedPracticeKeys = const {},
}) {
  return insertCoursePracticeSteps(
    buildCourseCategorySteps(features),
    cefr: cefr,
    completedPracticeKeys: completedPracticeKeys,
  );
}

String? courseCurrentCategoryKey(List<CourseCategoryStep> steps) {
  for (final step in steps) {
    if (!step.isComplete) return step.categoryKey;
  }
  return null;
}

/// A step is open only when every earlier step on the same path is complete.
/// Practice and article steps use the same gate.
bool courseStepIsOpen(List<CourseCategoryStep> steps, int index) {
  if (index < 0 || index >= steps.length) return false;
  for (var i = 0; i < index; i++) {
    if (!steps[i].isComplete) return false;
  }
  return true;
}

/// Synthetic CEFR path used when a language has no catalog articles yet.
List<GrammarCatalogFeature> buildPlaceholderCourseFeatures() {
  const leaves = <String, String>{
    'phonology': 'sounds',
    'orthography': 'letters',
    'morphology': 'words',
    'syntax': 'sentences',
    'lexicon_semantics': 'meaning',
    'pragmatics': 'context',
    'discourse': 'conversations',
  };
  final features = <GrammarCatalogFeature>[];
  var id = -1;
  var step = 1;
  for (final cefr in kCourseCefrOrder) {
    for (final category in kCoursePlaceholderCategories) {
      final leaf = leaves[category] ?? 'placeholder';
      features.add(
        GrammarCatalogFeature(
          id: id--,
          name: '$category.$leaf',
          articleTitle: '',
          articleDescription: '',
          cefr: cefr,
          lemmaCount: 0,
          step: step++,
        ),
      );
    }
  }
  return features;
}

double courseGooseBoardHeightFor({
  required CourseCefrLevel level,
  required double width,
  Set<String> completedPracticeKeys = const {},
}) {
  final steps = buildCoursePathSteps(
    level.items,
    cefr: level.cefr,
    completedPracticeKeys: completedPracticeKeys,
  );
  final height = courseGooseTrack(
    count: steps.length,
    width: width,
    seed: Object.hashAll([
      level.cefr,
      for (final step in steps) step.categoryKey,
    ]),
    startOnLeft: courseGooseStartsOnLeft(level.cefr),
  ).size.height;
  return height <= 0 ? 48.0 : height;
}
