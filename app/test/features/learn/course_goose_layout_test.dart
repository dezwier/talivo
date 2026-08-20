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
    test('places article steps plus a last center step', () {
      final track = courseGooseTrack(count: 12, width: 360);
      expect(track.steps, hasLength(13));
      expect((track.steps.last - track.center).distance, lessThan(1.0));

      final along = [
        for (final step in track.steps) _arcLengthAt(track.path, step),
      ];
      final gaps = [
        for (int i = 1; i < along.length; i++) along[i] - along[i - 1],
      ];
      for (final gap in gaps) {
        expect(gap, greaterThan(kCourseGooseMinStepSeparation - 4));
      }
      final typical = gaps.take(gaps.length - 1).reduce((a, b) => a + b) /
          (gaps.length - 1);
      expect(gaps.last, closeTo(typical, typical * 0.28));
    });

    test('next-level step uses the same spacing as numbered steps', () {
      final track = courseGooseTrack(count: 12, width: 360);
      final gaps = [
        for (int i = 1; i < track.steps.length; i++)
          (track.steps[i] - track.steps[i - 1]).distance,
      ];
      final numbered = gaps.sublist(0, gaps.length - 1);
      final typical = numbered.reduce((a, b) => a + b) / numbered.length;
      expect(gaps.last, closeTo(typical, typical * 0.22));
    });

    test('never places two steps on top of each other', () {
      final track = courseGooseTrack(count: 16, width: 360);
      for (int i = 0; i < track.steps.length; i++) {
        for (int j = i + 1; j < track.steps.length; j++) {
          expect(
            (track.steps[i] - track.steps[j]).distance,
            greaterThanOrEqualTo(kCourseGooseMinStepSeparation - 0.5),
          );
        }
      }
    });

    test('starts outside and winds inward', () {
      final track = courseGooseTrack(count: 12, width: 360);
      final firstR = (track.steps.first - track.center).distance;
      final lastR = (track.steps.last - track.center).distance;
      expect(firstR, greaterThan(lastR));
      expect(lastR, lessThan(1.0));
      for (final step in track.steps) {
        expect(step.dx, inInclusiveRange(0, track.size.width));
        expect(step.dy, inInclusiveRange(0, track.size.height));
      }
    });

    test('starts on the left and winds toward the top', () {
      final track = courseGooseTrack(count: 12, width: 360);
      expect(track.steps.first.dx, lessThan(track.center.dx));
      expect(track.steps[1].dy, lessThan(track.steps.first.dy));
    });

    test('uses a smaller board for fewer steps', () {
      final small = courseGooseTrack(count: 4, width: 360);
      final large = courseGooseTrack(count: 16, width: 360);
      final smallR = (small.steps.first - small.center).distance;
      final largeR = (large.steps.first - large.center).distance;
      expect(largeR, greaterThan(smallR + 20));
      expect(large.size.height, greaterThan(small.size.height));
    });

    test('keeps compact proportions when there are many steps', () {
      final few = courseGooseTrack(count: 12, width: 360);
      final many = courseGooseTrack(count: 30, width: 360);
      expect(many.steps, hasLength(31));
      expect(many.size.height, greaterThan(few.size.height + 24));
      expect(many.size.height, lessThan(400));
      expect(many.size.height / few.size.height, lessThan(2.0));
    });

    test('places every article even when there are more than 22', () {
      for (final count in [22, 28, 40, 50]) {
        final track = courseGooseTrack(count: count, width: 360);
        expect(track.steps, hasLength(count + 1), reason: 'count=$count');
        expect(
          (track.steps.last - track.center).distance,
          lessThan(1.0),
          reason: 'count=$count',
        );
        for (int i = 0; i < track.steps.length; i++) {
          for (int j = i + 1; j < track.steps.length; j++) {
            expect(
              (track.steps[i] - track.steps[j]).distance,
              greaterThanOrEqualTo(
                count >= 40
                    ? kCourseGooseStepSize
                    : kCourseGooseMinStepSeparation - 0.5,
              ),
              reason: 'count=$count i=$i j=$j',
            );
          }
        }
      }
    });

    test('grows a bit taller when there are around 50 steps', () {
      final medium = courseGooseTrack(count: 30, width: 360);
      final crowded = courseGooseTrack(count: 50, width: 360);
      expect(crowded.steps, hasLength(51));
      expect(crowded.size.height, greaterThan(medium.size.height));
      expect(crowded.size.height, lessThan(medium.size.height + 90));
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
