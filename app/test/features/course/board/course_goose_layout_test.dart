import 'package:archipelago/src/features/course/domain/course_cefr.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';

void main() {
  group('courseCefrTabGradient', () {
    test('A tabs use the step green gradient', () {
      expect(courseCefrTabGradient('A1'), kCourseGooseGreenGradient);
      expect(courseCefrTabGradient('a2'), kCourseGooseGreenGradient);
      expect(courseCefrTabAccent('A1'), kCourseGooseDoneGreenDeep);
    });

    test('B tabs use a matching blue gradient', () {
      expect(courseCefrTabGradient('B1'), kCourseGooseBlueGradient);
      expect(courseCefrTabGradient('B2'), kCourseGooseBlueGradient);
      expect(courseCefrTabAccent('B1'), kCourseGooseBlueDeep);
    });

    test('C tabs use the step gold gradient', () {
      expect(courseCefrTabGradient('C1'), kCourseGooseGoldGradient);
      expect(courseCefrTabGradient('C2'), kCourseGooseGoldGradient);
      expect(courseCefrTabAccent('C1'), kCourseGooseCurrentGoldDeep);
    });
  });

  group('coursePathBackgroundAlignX', () {
    test('maps A1 to the left of one panorama and C2 to the right', () {
      expect(coursePathBackgroundPanelIndex('A1'), 0);
      expect(coursePathBackgroundPanelIndex(null), 0);
      expect(coursePathBackgroundPanelIndex('A2'), 1);
      expect(coursePathBackgroundPanelIndex('C1'), 4);
      expect(coursePathBackgroundPanelIndex('C2'), 5);
      expect(coursePathBackgroundAlignX('A1'), -1);
      expect(coursePathBackgroundAlignX('C2'), 1);
      expect(coursePathBackgroundAlignX('A2'), closeTo(-0.6, 0.001));
    });

    test('panorama height follows the asset aspect, not the card', () {
      expect(coursePathBackgroundPanoramaHeight(400), 1600);
      expect(
        coursePathBackgroundPanoramaHeight(400) /
            (400 * kCourseCefrOrder.length),
        closeTo(
          kCoursePathBackgroundPixelSize.height /
              kCoursePathBackgroundPixelSize.width,
          0.0001,
        ),
      );
    });
  });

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

    test('starts at the top and alternates left and right', () {
      final track = courseGooseTrack(count: 7, width: 360);
      expect(track.steps.first.dx, lessThan(track.center.dx));
      expect(track.steps.first.dy, lessThan(track.center.dy));
      expect(track.steps.last.dy, greaterThan(track.steps.first.dy));
      for (int i = 0; i < track.steps.length; i++) {
        final onLeft = track.steps[i].dx < track.center.dx;
        expect(onLeft, i.isEven);
        expect(track.steps[i].dx, inInclusiveRange(0, track.size.width));
        expect(track.steps[i].dy, inInclusiveRange(0, track.size.height));
        if (i > 0) {
          expect(track.steps[i].dy, greaterThan(track.steps[i - 1].dy));
        }
      }
    });

    test('uses a smaller board for fewer steps', () {
      final small = courseGooseTrack(count: 4, width: 360);
      final large = courseGooseTrack(count: 7, width: 360);
      expect(large.size.height, greaterThan(small.size.height));
    });

    test('keeps consecutive steps on opposite halves', () {
      final leftFirst = courseGooseTrack(count: 7, width: 360, seed: 42);
      final rightFirst = courseGooseTrack(
        count: 7,
        width: 360,
        seed: 42,
        startOnLeft: false,
      );
      for (int i = 0; i < leftFirst.steps.length; i++) {
        expect(leftFirst.steps[i].dx, greaterThan(kCourseGooseBoardPad - 1));
        expect(leftFirst.steps[i].dx, lessThan(360 - kCourseGooseBoardPad + 1));
        expect(leftFirst.steps[i].dx < leftFirst.center.dx, i.isEven);
        expect(rightFirst.steps[i].dx < rightFirst.center.dx, i.isOdd);
      }
    });

    test('jitters x within each half and stays stable for a seed', () {
      final a = courseGooseTrack(count: 7, width: 360, seed: 7);
      final b = courseGooseTrack(count: 7, width: 360, seed: 7);
      final c = courseGooseTrack(count: 7, width: 360, seed: 11);
      expect(
          a.steps.map((s) => s.dx).toList(), b.steps.map((s) => s.dx).toList());
      final startOnLeft = a.steps.first.dx < a.center.dx;
      final sameSideXs = [
        for (int i = 0; i < a.steps.length; i++)
          if ((a.steps[i].dx < a.center.dx) == startOnLeft) a.steps[i].dx,
      ];
      expect(sameSideXs.toSet().length, greaterThan(1));
      expect(
        a.steps.map((s) => s.dx.round()).toList(),
        isNot(c.steps.map((s) => s.dx.round()).toList()),
      );
    });

    test('different CEFR seeds change x even with the same category count', () {
      final keys = ['orthography', 'phonology', 'syntax'];
      final a1 = Object.hashAll(['A1', ...keys]);
      final a2 = Object.hashAll(['A2', ...keys]);
      final trackA1 = courseGooseTrack(count: 3, width: 360, seed: a1);
      final trackA2 = courseGooseTrack(count: 3, width: 360, seed: a2);
      expect(
        trackA1.steps.map((s) => s.dx.round()).toList(),
        isNot(trackA2.steps.map((s) => s.dx.round()).toList()),
      );
    });

    test('even CEFR levels start left and odd levels start right', () {
      expect(courseGooseStartsOnLeft('A1'), isTrue);
      expect(courseGooseStartsOnLeft('A2'), isFalse);
      expect(courseGooseStartsOnLeft('B1'), isTrue);
      expect(courseGooseStartsOnLeft('B2'), isFalse);
      expect(courseGooseStartsOnLeft('C1'), isTrue);
      expect(courseGooseStartsOnLeft('C2'), isFalse);
      final a1 = courseGooseTrack(
        count: 3,
        width: 360,
        startOnLeft: courseGooseStartsOnLeft('A1'),
      );
      final a2 = courseGooseTrack(
        count: 3,
        width: 360,
        startOnLeft: courseGooseStartsOnLeft('A2'),
      );
      expect(a1.steps.first.dx, lessThan(a1.center.dx));
      expect(a2.steps.first.dx, greaterThan(a2.center.dx));
    });

    test('path passes through each step center', () {
      final track = courseGooseTrack(count: 7, width: 360, seed: 3);
      for (final step in track.steps) {
        final nearest = track.path
            .map((p) => (p - step).distance)
            .reduce((a, b) => a < b ? a : b);
        expect(nearest, lessThan(1.5));
      }
    });

    test('path arrives at each step from above its center', () {
      final track = courseGooseTrack(count: 7, width: 360, seed: 3);
      for (int i = 1; i < track.steps.length; i++) {
        final node = track.steps[i];
        final approach = [
          for (final point in track.path)
            if (point.dy < node.dy - 4 && point.dy > node.dy - 28) point,
        ];
        expect(approach, isNotEmpty, reason: 'step $i should have an approach');
        for (final point in approach) {
          expect(
            (point.dx - node.dx).abs(),
            lessThan(16),
            reason: 'step $i should be entered through its center',
          );
        }
      }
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
