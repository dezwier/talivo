import 'package:archipelago/src/features/learn/domain/course_cefr.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter_test/flutter_test.dart';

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

  group('buildCourseCategorySteps', () {
    test('groups articles by category in article-step order', () {
      final steps = buildCourseCategorySteps([
        _feature(id: 3, cefr: 'A1', step: 4, name: 'syntax.word_order'),
        _feature(id: 1, cefr: 'A1', step: 1, name: 'phonology.vowels'),
        _feature(id: 2, cefr: 'A1', step: 2, name: 'phonology.stress'),
        _feature(id: 4, cefr: 'A1', step: 3, name: 'phonology.rhythm'),
        _feature(id: 5, cefr: 'A1', step: 5, name: 'orthography.letters'),
      ]);

      expect(steps.map((s) => s.categoryKey).toList(), [
        'phonology',
        'syntax',
        'orthography',
      ]);
      expect(steps[0].items.map((f) => f.id).toList(), [1, 2, 4]);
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

  group('buildCoursePathSteps', () {
    test(
        'inserts practice after every two article steps and ends with practice',
        () {
      final features = [
        _feature(id: 1, cefr: 'A1', step: 1, name: 'phonology.vowels'),
        _feature(id: 2, cefr: 'A1', step: 2, name: 'orthography.letters'),
        _feature(id: 3, cefr: 'A1', step: 3, name: 'morphology.words'),
        _feature(id: 4, cefr: 'A1', step: 4, name: 'syntax.order'),
        _feature(id: 5, cefr: 'A1', step: 5, name: 'pragmatics.tone'),
      ];
      final steps = buildCoursePathSteps(features, cefr: 'A1');
      expect(
        steps.map((s) => s.isPractice ? 'P' : s.categoryKey).toList(),
        [
          'phonology',
          'orthography',
          'P',
          'morphology',
          'syntax',
          'pragmatics',
          'P',
        ],
      );
      expect(steps.last.isPractice, isTrue);
      final practices = steps.where((s) => s.isPractice).toList();
      expect(practices[0].items.map((f) => f.id).toList(), [1, 2]);
      expect(practices[1].items.map((f) => f.id).toList(), [3, 4, 5]);
    });

    test('folds a leftover article into the last run so the path ends A A A P',
        () {
      final features = [
        _feature(id: 1, cefr: 'A1', step: 1, name: 'phonology.vowels'),
        _feature(id: 2, cefr: 'A1', step: 2, name: 'orthography.letters'),
        _feature(id: 3, cefr: 'A1', step: 3, name: 'morphology.words'),
      ];
      final steps = buildCoursePathSteps(features, cefr: 'A1');
      expect(steps.where((s) => s.isPractice), hasLength(1));
      expect(steps.last.isPractice, isTrue);
      expect(
        steps.take(3).map((s) => s.categoryKey).toList(),
        ['phonology', 'orthography', 'morphology'],
      );
      expect(steps.last.items.map((f) => f.id).toList(), [1, 2, 3]);
    });

    test('never places fewer than two article steps between practices', () {
      for (var n = 2; n <= 7; n++) {
        final sizes = coursePracticeArticleGroupSizes(n);
        expect(sizes.last, greaterThanOrEqualTo(2), reason: 'n=$n $sizes');
        for (final size in sizes) {
          expect(size, greaterThanOrEqualTo(2), reason: 'n=$n $sizes');
        }
        expect(sizes.fold<int>(0, (sum, size) => sum + size), n);
      }
    });

    test('practice samples from the preceding article group only', () {
      final features = [
        _feature(id: 1, cefr: 'A1', step: 1, name: 'phonology.vowels'),
        _feature(id: 2, cefr: 'A1', step: 2, name: 'orthography.letters'),
        _feature(id: 3, cefr: 'A1', step: 3, name: 'morphology.words'),
        _feature(id: 4, cefr: 'A1', step: 4, name: 'syntax.order'),
      ];
      final steps = buildCoursePathSteps(features, cefr: 'A1');
      final practices = steps.where((s) => s.isPractice).toList();
      expect(practices, hasLength(2));
      expect(practices[0].items.map((f) => f.id).toList(), [1, 2]);
      expect(practices[1].items.map((f) => f.id).toList(), [3, 4]);
    });

    test('practice steps stay closed until every previous step is complete',
        () {
      final unread = buildCoursePathSteps(
        [
          _feature(id: 1, cefr: 'A1', step: 1, name: 'phonology.vowels'),
          _feature(id: 2, cefr: 'A1', step: 2, name: 'orthography.letters'),
          _feature(id: 3, cefr: 'A1', step: 3, name: 'morphology.words'),
          _feature(id: 4, cefr: 'A1', step: 4, name: 'syntax.order'),
        ],
        cefr: 'A1',
      );
      expect(unread[2].isPractice, isTrue);
      expect(unread[5].isPractice, isTrue);
      expect(courseStepIsOpen(unread, 0), isTrue);
      expect(courseStepIsOpen(unread, 1), isFalse);
      expect(courseStepIsOpen(unread, 2), isFalse);
      expect(courseStepIsOpen(unread, 5), isFalse);

      final firstGroupDone = buildCoursePathSteps(
        [
          _feature(
            id: 1,
            cefr: 'A1',
            step: 1,
            name: 'phonology.vowels',
            articleRead: true,
          ),
          _feature(
            id: 2,
            cefr: 'A1',
            step: 2,
            name: 'orthography.letters',
            articleRead: true,
          ),
          _feature(id: 3, cefr: 'A1', step: 3, name: 'morphology.words'),
          _feature(id: 4, cefr: 'A1', step: 4, name: 'syntax.order'),
        ],
        cefr: 'A1',
      );
      expect(firstGroupDone[2].isPractice, isTrue);
      expect(firstGroupDone[2].isComplete, isFalse);
      expect(courseCurrentCategoryKey(firstGroupDone), 'practice-A1-0');
      expect(courseStepIsOpen(firstGroupDone, 2), isTrue);
      expect(courseStepIsOpen(firstGroupDone, 3), isFalse);
      expect(courseStepIsOpen(firstGroupDone, 5), isFalse);

      final firstPracticeDone = buildCoursePathSteps(
        [
          _feature(
            id: 1,
            cefr: 'A1',
            step: 1,
            name: 'phonology.vowels',
            articleRead: true,
          ),
          _feature(
            id: 2,
            cefr: 'A1',
            step: 2,
            name: 'orthography.letters',
            articleRead: true,
          ),
          _feature(id: 3, cefr: 'A1', step: 3, name: 'morphology.words'),
          _feature(id: 4, cefr: 'A1', step: 4, name: 'syntax.order'),
        ],
        cefr: 'A1',
        completedPracticeKeys: {'practice-A1-0'},
      );
      expect(courseStepIsOpen(firstPracticeDone, 3), isTrue);
      expect(courseStepIsOpen(firstPracticeDone, 5), isFalse);
    });

    test('practice is not complete just because preceding articles are read',
        () {
      final steps = buildCoursePathSteps(
        [
          _feature(
            id: 1,
            cefr: 'A1',
            step: 1,
            name: 'phonology.vowels',
            articleRead: true,
          ),
          _feature(
            id: 2,
            cefr: 'A1',
            step: 2,
            name: 'orthography.letters',
            articleRead: true,
          ),
          _feature(id: 3, cefr: 'A1', step: 3, name: 'morphology.words'),
          _feature(id: 4, cefr: 'A1', step: 4, name: 'syntax.order'),
        ],
        cefr: 'A1',
      );
      expect(steps[2].isPractice, isTrue);
      expect(steps[2].isComplete, isFalse);
      expect(steps[2].practiceComplete, isFalse);
      expect(
        steps[2].items.every((f) => f.articleRead),
        isTrue,
      );

      final lostFlag = CourseCategoryStep(
        categoryKey: 'practice-A1-0',
        items: steps[2].items,
      );
      expect(lostFlag.isPractice, isFalse);
      expect(lostFlag.isComplete, isFalse);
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

    test('hub practice unlocks only after the first A1 practice is done', () {
      expect(courseHubPracticeUnlocked({}), isFalse);
      expect(courseHubPracticeUnlocked({'practice-A2-0'}), isFalse);
      expect(courseHubPracticeUnlocked({'practice-A1-0'}), isTrue);
      expect(
        courseHubPracticeUnlocked({'practice-A1-0', 'practice-A2-0'}),
        isTrue,
      );
    });

    test('A2 stays locked until A1 articles and practice are done', () {
      final articlesRead = buildCourseCefrLevels([
        _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
        _feature(id: 2, cefr: 'A1', step: 2, articleRead: true),
        _feature(id: 3, cefr: 'A2', step: 3),
      ]);

      expect(courseCefrLevelUnlocked('A1', articlesRead), isTrue);
      expect(courseCefrLevelUnlocked('A2', articlesRead), isFalse);
      expect(courseCurrentCefr(articlesRead), 'A1');
      expect(articlesRead.first.isComplete, isFalse);

      final practiceDone = buildCourseCefrLevels(
        [
          _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
          _feature(id: 2, cefr: 'A1', step: 2, articleRead: true),
          _feature(id: 3, cefr: 'A2', step: 3),
        ],
        completedPracticeKeys: {'practice-A1-0'},
      );

      expect(courseCefrLevelUnlocked('A2', practiceDone), isTrue);
      expect(courseCurrentCefr(practiceDone), 'A2');
      expect(practiceDone.first.isComplete, isTrue);
    });

    test('current level is the last CEFR when articles and practices are done',
        () {
      final levels = buildCourseCefrLevels(
        [
          _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
          _feature(id: 2, cefr: 'A2', step: 2, articleRead: true),
          _feature(id: 3, cefr: 'B1', step: 3, articleRead: true),
        ],
        completedPracticeKeys: {
          'practice-A1-0',
          'practice-A2-0',
          'practice-B1-0',
        },
      );

      expect(courseCefrLevelUnlocked('B1', levels), isTrue);
      expect(courseCurrentCefr(levels), 'B1');
    });

    test('next unread walks earlier levels before later ones', () {
      final levels = buildCourseCefrLevels([
        _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
        _feature(id: 2, cefr: 'A1', step: 2),
        _feature(id: 3, cefr: 'A2', step: 3),
      ]);

      expect(courseNextUnreadFeature(levels)?.id, 2);
      expect(courseUnreadArticleCount(levels), 2);
      expect(courseReadArticleCount(levels), 1);
    });

    test('next unread is null when every article is read', () {
      final levels = buildCourseCefrLevels([
        _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
        _feature(id: 2, cefr: 'A2', step: 2, articleRead: true),
      ]);

      expect(courseNextUnreadFeature(levels), isNull);
      expect(courseUnreadArticleCount(levels), 0);
      expect(courseReadArticleCount(levels), 2);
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

  group('buildPlaceholderCourseFeatures', () {
    test('covers every CEFR level with sounds, letters, and words', () {
      final features = buildPlaceholderCourseFeatures();
      final levels = buildCourseCefrLevels(features);
      expect(levels.map((l) => l.cefr).toList(), kCourseCefrOrder);
      for (final level in levels) {
        final keys = buildCourseCategorySteps(level.items)
            .map((s) => s.categoryKey)
            .toList();
        expect(keys, containsAll(['phonology', 'orthography', 'morphology']));
        expect(keys.length, kCourseMaxCategorySteps);
      }
    });
  });

  group('courseNextPathAction', () {
    test('returns the first unread article', () {
      final levels = buildCourseCefrLevels([
        _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
        _feature(id: 2, cefr: 'A1', step: 2),
        _feature(id: 3, cefr: 'A2', step: 3),
      ]);
      final action = courseNextPathAction(levels)!;
      expect(action.isComplete, isFalse);
      expect(action.isPractice, isFalse);
      expect(action.feature?.id, 2);
      expect(action.cefr, 'A1');
      expect(action.lessonNumber, 2);
      expect(action.progress, closeTo(0.5, 0.001));
    });

    test('returns path practice after a finished article group', () {
      final levels = buildCourseCefrLevels(
        [
          _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
          _feature(id: 2, cefr: 'A1', step: 2, articleRead: true),
        ],
      );
      final action = courseNextPathAction(levels)!;
      expect(action.isPractice, isTrue);
      expect(action.practiceStep?.categoryKey, 'practice-A1-0');
      expect(action.progress, 1);
    });

    test('marks the path complete when every step is done', () {
      final levels = buildCourseCefrLevels(
        [
          _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
          _feature(id: 2, cefr: 'A1', step: 2, articleRead: true),
        ],
        completedPracticeKeys: {'practice-A1-0'},
      );
      final action = courseNextPathAction(levels)!;
      expect(action.isComplete, isTrue);
      expect(action.progress, 1);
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
