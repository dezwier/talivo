import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';

GrammarCatalogFeature _feature({
  required int id,
  required String cefr,
  int? step,
  bool articleRead = false,
  String name = 'phonology.example',
}) {
  return GrammarCatalogFeature(
    id: id,
    name: name,
    articleTitle: 'Article $id',
    articleDescription: 'Desc $id',
    cefr: cefr,
    lemmaCount: 0,
    step: step,
    articleRead: articleRead,
  );
}

void main() {
  group('courseGooseTrack', () {
    test('places one path point per category step', () {
      final track = courseGooseTrack(count: 7, width: 360);
      expect(track.steps, hasLength(7));

      final along = [
        for (final step in track.steps) _arcLengthAt(track.path, step),
      ];
      final gaps = [
        for (int i = 1; i < along.length; i++) along[i] - along[i - 1],
      ];
      for (final gap in gaps) {
        expect(gap, greaterThan(kCourseGooseMinStepSeparation - 4));
      }
    });

    test('never places two steps on top of each other', () {
      final track = courseGooseTrack(count: 7, width: 360);
      for (int i = 0; i < track.steps.length; i++) {
        for (int j = i + 1; j < track.steps.length; j++) {
          expect(
            (track.steps[i] - track.steps[j]).distance,
            greaterThanOrEqualTo(kCourseGooseMinStepSeparation - 0.5),
          );
        }
      }
    });

    test('path curls off the straight line between steps', () {
      final track = courseGooseTrack(count: 7, width: 360);
      for (int i = 0; i < track.steps.length - 1; i++) {
        final a = track.steps[i];
        final b = track.steps[i + 1];
        var maxDev = 0.0;
        for (final point in track.path) {
          if (point.dy <= a.dy + 2 || point.dy >= b.dy - 2) continue;
          final d = _distanceToSegment(point, a, b);
          if (d > maxDev) maxDev = d;
        }
        expect(maxDev, greaterThan(12), reason: 'segment $i should be a C');
      }
    });

    test('starts top-left then alternates down-right and down-left', () {
      final track = courseGooseTrack(count: 7, width: 360);
      expect(track.steps.first.dx, lessThan(track.center.dx));
      expect(track.steps.first.dy, lessThan(track.center.dy));
      expect(track.steps[1].dx, greaterThan(track.steps.first.dx));
      expect(track.steps[1].dy, greaterThan(track.steps.first.dy));
      expect(track.steps[2].dx, lessThan(track.steps[1].dx));
      expect(track.steps[2].dy, greaterThan(track.steps[1].dy));
      expect(track.steps[3].dx, greaterThan(track.steps[2].dx));
      expect(track.steps.last.dy, greaterThan(track.steps.first.dy));
      for (final step in track.steps) {
        expect(step.dx, inInclusiveRange(0, track.size.width));
        expect(step.dy, inInclusiveRange(0, track.size.height));
      }
    });

    test('uses a smaller board for fewer steps', () {
      final small = courseGooseTrack(count: 4, width: 360);
      final large = courseGooseTrack(count: 7, width: 360);
      expect(large.size.height, greaterThan(small.size.height));
    });

    test('keeps steps inside the padded board', () {
      final track = courseGooseTrack(count: 7, width: 360);
      for (final step in track.steps) {
        expect(step.dx, greaterThan(kCourseGooseBoardPad - 1));
        expect(step.dx, lessThan(360 - kCourseGooseBoardPad + 1));
      }
    });
  });

  group('buildCourseCategorySteps', () {
    test('groups articles by category in canonical order', () {
      final steps = buildCourseCategorySteps([
        _feature(id: 3, cefr: 'A1', step: 3, name: 'syntax.word_order'),
        _feature(id: 1, cefr: 'A1', step: 1, name: 'phonology.vowels'),
        _feature(id: 2, cefr: 'A1', step: 2, name: 'phonology.stress'),
        _feature(id: 4, cefr: 'A1', step: 4, name: 'orthography.letters'),
      ]);

      expect(steps.map((s) => s.categoryKey).toList(), [
        'orthography',
        'phonology',
        'syntax',
      ]);
      expect(steps[1].items.map((f) => f.id).toList(), [1, 2]);
    });

    test('merges overflow into the last step when there are more than 7', () {
      final features = [
        _feature(id: 1, cefr: 'A1', step: 1, name: 'introduction.start'),
        _feature(id: 2, cefr: 'A1', step: 2, name: 'phonology.vowels'),
        _feature(id: 3, cefr: 'A1', step: 3, name: 'orthography.letters'),
        _feature(id: 4, cefr: 'A1', step: 4, name: 'morphology.cases'),
        _feature(id: 5, cefr: 'A1', step: 5, name: 'syntax.order'),
        _feature(id: 6, cefr: 'A1', step: 6, name: 'lexicon_semantics.words'),
        _feature(id: 7, cefr: 'A1', step: 7, name: 'discourse.texts'),
        _feature(id: 8, cefr: 'A1', step: 8, name: 'pragmatics.tone'),
      ];
      final steps = buildCourseCategorySteps(features);
      expect(steps, hasLength(kCourseMaxCategorySteps));
      expect(steps.last.categoryKey, 'discourse');
      expect(steps.last.items.map((f) => f.id).toList(), [7, 8]);
    });

    test('current category is the first incomplete step', () {
      final steps = buildCourseCategorySteps([
        _feature(
          id: 1,
          cefr: 'A1',
          step: 1,
          name: 'phonology.vowels',
          articleRead: true,
        ),
        _feature(id: 2, cefr: 'A1', step: 2, name: 'orthography.letters'),
        _feature(id: 3, cefr: 'A1', step: 3, name: 'syntax.order'),
      ]);
      expect(courseCurrentCategoryKey(steps), 'orthography');
    });

    test('openFeature is the next unread article, else the first', () {
      final unread = CourseCategoryStep(
        categoryKey: 'phonology',
        items: [
          _feature(
            id: 1,
            cefr: 'A1',
            name: 'phonology.a',
            articleRead: true,
          ),
          _feature(id: 2, cefr: 'A1', name: 'phonology.b'),
        ],
      );
      expect(unread.openFeature.id, 2);

      final done = CourseCategoryStep(
        categoryKey: 'phonology',
        items: [
          _feature(
            id: 1,
            cefr: 'A1',
            name: 'phonology.a',
            articleRead: true,
          ),
          _feature(
            id: 2,
            cefr: 'A1',
            name: 'phonology.b',
            articleRead: true,
          ),
        ],
      );
      expect(done.openFeature.id, 1);
      expect(done.isComplete, isTrue);
    });
  });

  group('courseNextCefr', () {
    test('returns the following CEFR, and null after C2', () {
      expect(courseNextCefr('A1'), 'A2');
      expect(courseNextCefr('B1'), 'B2');
      expect(courseNextCefr('C2'), isNull);
    });
  });

  group('CEFR lock and current level', () {
    test('A1 is always unlocked; A2 is locked until all A1 articles are read',
        () {
      final levels = buildCourseCefrLevels([
        _feature(id: 1, cefr: 'A1', step: 1),
        _feature(id: 2, cefr: 'A1', step: 2),
        _feature(id: 3, cefr: 'A2', step: 3),
      ]);

      expect(courseCefrLevelUnlocked('A1', levels), isTrue);
      expect(courseCefrLevelUnlocked('A2', levels), isFalse);
      expect(courseCurrentCefr(levels), 'A1');
    });

    test('A2 unlocks when every A1 article is read', () {
      final levels = buildCourseCefrLevels([
        _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
        _feature(id: 2, cefr: 'A1', step: 2, articleRead: true),
        _feature(id: 3, cefr: 'A2', step: 3),
      ]);

      expect(courseCefrLevelUnlocked('A1', levels), isTrue);
      expect(courseCefrLevelUnlocked('A2', levels), isTrue);
      expect(courseCurrentCefr(levels), 'A2');
    });

    test('current level is the last CEFR when every article is read', () {
      final levels = buildCourseCefrLevels([
        _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
        _feature(id: 2, cefr: 'A2', step: 2, articleRead: true),
        _feature(id: 3, cefr: 'B1', step: 3, articleRead: true),
      ]);

      expect(courseCefrLevelUnlocked('B1', levels), isTrue);
      expect(courseCurrentCefr(levels), 'B1');
    });

    test('sorts articles by step then id within a level', () {
      final levels = buildCourseCefrLevels([
        _feature(id: 3, cefr: 'A1', step: 2),
        _feature(id: 1, cefr: 'A1', step: 2),
        _feature(id: 2, cefr: 'A1', step: 1),
      ]);

      expect(levels, hasLength(1));
      expect(levels.first.items.map((f) => f.id).toList(), [2, 1, 3]);
    });

    test('unlock hint points at the first incomplete previous level', () {
      final levels = buildCourseCefrLevels([
        _feature(id: 1, cefr: 'A1', step: 1),
        _feature(id: 2, cefr: 'A2', step: 2),
        _feature(id: 3, cefr: 'B1', step: 3),
      ]);

      final hint = courseUnlockHint('B1', levels);
      expect(hint, isNotNull);
      expect(hint!.level, 'A1');
      expect(hint.nextLevel, 'A2');
    });
  });
}

double _arcLengthAt(List<Offset> path, Offset point) {
  if (path.length < 2) return 0;
  var bestS = 0.0;
  var bestD = double.infinity;
  var s = 0.0;
  for (int i = 1; i < path.length; i++) {
    final a = path[i - 1];
    final b = path[i];
    final ab = b - a;
    final len = ab.distance;
    if (len < 1e-9) continue;
    final t =
        ((point.dx - a.dx) * ab.dx + (point.dy - a.dy) * ab.dy) / (len * len);
    final clamped = t.clamp(0.0, 1.0);
    final q = Offset.lerp(a, b, clamped)!;
    final d = (point - q).distanceSquared;
    if (d < bestD) {
      bestD = d;
      bestS = s + len * clamped;
    }
    s += len;
  }
  return bestS;
}

double _distanceToSegment(Offset point, Offset a, Offset b) {
  final ab = b - a;
  final len = ab.distance;
  if (len < 1e-9) return (point - a).distance;
  final t =
      ((point.dx - a.dx) * ab.dx + (point.dy - a.dy) * ab.dy) / (len * len);
  final q = Offset.lerp(a, b, t.clamp(0.0, 1.0))!;
  return (point - q).distance;
}
