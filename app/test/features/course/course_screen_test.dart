import 'dart:async';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_reset_signal.dart';
import 'package:archipelago/src/features/course/presentation/screens/course_screen.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_overlay.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_preview.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';
import 'package:archipelago/src/common_widgets/in_place_page.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_path_strip.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_sheet.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_stop_sheet.dart';
import 'package:archipelago/src/features/course/presentation/widgets/course_lesson_start_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/new_course_sheet.dart';
import 'package:archipelago/src/features/course/presentation/widgets/lesson/theory_question_exercise_widget.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/pump_app.dart';
import 'course_fakes.dart';
import 'theory_card_fixtures.dart';

User _user({String learning = 'it', int id = 7}) => User(
      id: id,
      username: 'tester',
      email: 'tester@example.com',
      langNative: 'en',
      langLearning: learning,
      createdAt: '2026-01-01T00:00:00Z',
    );

Finder _inStart(String key) => find.descendant(
      of: find.byKey(const ValueKey<String>(CourseLessonStartCard.cardKey)),
      matching: find.byKey(ValueKey<String>(key)),
    );

/// A lesson of the today card, wherever it is: its main button or its cell in the band.
Finder _lesson(String main, String cell) => find.byWidgetPredicate(
      (widget) => widget.key == ValueKey<String>(main) || widget.key == ValueKey<String>(cell),
      description: 'lesson $main / $cell',
    );
final _learnStart = _lesson(CoursePathStrip.learnKey, CoursePathStrip.learnCellKey);
final _reviewMini = _lesson(CoursePathStrip.reviewKey, CoursePathStrip.reviewCellKey);
final _practiceMini = find.byKey(const ValueKey<String>(CoursePathStrip.practiceCellKey));

/// The path part of the today card (its label): a tap there opens the board.
final _pathTop = find.descendant(
  of: find.byKey(const ValueKey<String>(CoursePathStrip.stripKey)),
  matching: find.textContaining(' · stop '),
);

/// Whether the start card's button or tile [finder] can be tapped.
bool _enabled(WidgetTester tester, Finder finder) {
  final widget = tester.widget(finder);
  return switch (widget) {
    ButtonStyleButton() => widget.onPressed != null,
    InkWell() => widget.onTap != null,
    _ => throw StateError('not a start control: $widget'),
  };
}

/// Closes the card over the dim: a tap on the dim above it, then the card's audio stop.
Future<void> closeCard(WidgetTester tester) async {
  final dim = tester.getRect(find.byKey(const ValueKey(TheoryCardOverlay.barrierKey)));
  final card = tester.getRect(find.byType(TheoryCardPreview));
  await tester.tapAt(Offset(dim.center.dx, (dim.top + card.top) / 2));
  await tester.pumpAndSettle();
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}

/// The API of the Course: [board] as it stands there (null: no connection) and, by id or as what is
/// due, the cards.
class _Api implements CourseTransport {
  Map<String, dynamic>? board;
  int boardGets = 0;

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) async {
    if (path == '/course') boardGets++;
    if (board == null) throw NetworkException('offline');
    return path == '/course' ? board : const <String, dynamic>{};
  }

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    final ids = (body! as Map)['card_ids'] as List<int>?;
    return ids == null ? [questionFirstJson()] : [for (final id in ids) ruleFirstJson(id: id)];
  }

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();
}

/// `GET /course` of two cards: 21, new unless [learned], and 12, in the deck and due unless [reviewed].
Map<String, dynamic> _boardJson({bool learned = false, bool reviewed = false}) => {
      'native_language': 'en',
      'learning_language': 'it',
      'generation': 1,
      'steps': [
        for (final (id, inDeck, bin, due) in [(12, true, 2, !reviewed), (21, learned, learned ? 1 : 0, false)])
          {
            'id': id,
            'name': 'n$id',
            'category': 'morphology',
            'cefr': 'A1',
            'step': id,
            'title': 'Card $id',
            'has_card': true,
            'in_deck': inDeck,
            'leitner_bin': bin,
            'due': due,
          },
      ],
    };

void main() {
  late AuthProvider auth;
  late List<PendingLesson> sent;

  final originalSend = LessonService.send;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugReset();
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    sent = [];
    LessonService.send = (lesson) async => sent.add(lesson);
    AnswerSounds.debugOnPlay = (_) {};
    mockAudioPlayerChannels();
  });
  tearDown(() {
    auth.dispose();
    LessonService.send = originalSend;
    AnswerSounds.debugOnPlay = null;
  });

  Future<void> pumpScreen(WidgetTester tester, CourseService service,
      {bool settle = true, bool isCurrentTab = true, LessonCompletionNotifier? completions}) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
    await pumpLocalizedApp(
      tester,
      CourseScreen(
        isCurrentTab: isCurrentTab,
        service: service,
      ),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        if (completions != null) ChangeNotifierProvider<LessonCompletionNotifier>.value(value: completions),
      ],
      size: const Size(420, 1600),
    );
    if (settle) await tester.pumpAndSettle();
  }

  /// The hub's path strip opens the whole board on its own page.
  Future<void> openBoard(WidgetTester tester) async {
    await tester.tap(_pathTop);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(CourseScreen.boardKey)), findsOneWidget);
  }

  Finder pageGone() => find.byKey(const ValueKey(CourseScreen.boardKey));

  testWidgets('shows the board of the pair with its states and the due count', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 2),
        courseStep(2, inDeck: true, bin: 1, due: true),
        courseStep(3),
        courseStep(4, hasCard: false),
      ]),
    });
    await pumpScreen(tester, service);

    expect(service.boardCalls, ['en-it']);
    expect(find.text('A1 · stop 1 of 1'), findsOneWidget, reason: 'the hub: the strip');
    expect(find.byType(LeitnerDistributionCard), findsOneWidget, reason: 'and the bins');
    expect(find.text('Review 1 card'), findsOneWidget);
    expect(find.byKey(ValueKey(CourseGooseStep.stepKey('A1-0'))), findsNothing, reason: 'the board is on its page');
    await openBoard(tester);
    expect(find.byKey(ValueKey(CourseGooseStep.stepKey('A1-0'))), findsOneWidget, reason: 'one stop: Forms');
    expect(find.text('2/4'), findsOneWidget, reason: 'two of its four cards added');
    expect(find.byKey(ValueKey(CourseGooseStep.dueKey('A1-0'))), findsOneWidget);
    expect(find.byKey(const ValueKey(CourseGooseStep.continueKey)), findsOneWidget);
    expect(find.byKey(ValueKey(CourseGooseStep.stepKey('A1-1'))), findsNothing, reason: 'no practice after it');
    expect(find.text('Card 4'), findsNothing, reason: 'the cards are in the stop');
    await tester.tap(find.byKey(const ValueKey(InPlacePage.backKey)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(CourseScreen.boardKey)), findsNothing, reason: 'back to the hub');
    expect(_enabled(tester, _reviewMini), isTrue);
  });

  testWidgets('while the board loads: the skeleton, no spinner', (tester) async {
    final service = FakeCourseService()..holdBoard('en', 'it');
    await pumpScreen(tester, service, settle: false);
    await tester.pump();

    expect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final bone = tester.getRect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.stripKey)));
    // A learner with a card in the deck: the card with its band of Review and Practice.
    service.releaseBoard('en', 'it', courseBoard([courseStep(1, inDeck: true, bin: 1), courseStep(2)]));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)), findsNothing);
    final strip = tester.getRect(find.byKey(const ValueKey(CoursePathStrip.stripKey)));
    expect(find.byKey(const ValueKey<String>(CourseLessonStartCard.cardKey)), findsNothing,
        reason: "today's lessons are in the path card");
    expect(bone.height, closeTo(strip.height, 1), reason: "the skeleton has the today card's slot, at its size");
  });

  testWidgets('no cards yet: the course is being prepared', (tester) async {
    await pumpScreen(tester, FakeCourseService());
    expect(find.text('The course for this language is being prepared. Check back soon.'), findsOneWidget);
    expect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)), findsNothing);
  });

  testWidgets('a free learner at A2: Unlock A2 opens Premium, then the board loads again', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 2),
        courseStep(2, cefr: 'A2', locked: true),
      ]),
    });
    await pumpScreen(tester, service);
    expect(find.text('Unlock A2'), findsWidgets);
    expect(_enabled(tester, _learnStart), isTrue);
    await tester.tap(_learnStart);
    await tester.pumpAndSettle();
    expect(find.byType(PremiumComparisonDrawer), findsOneWidget);
    expect(service.reviewCalls, isEmpty, reason: 'no lesson');

    service.boards['en-it'] = courseBoard([courseStep(1, inDeck: true, bin: 2), courseStep(2, cefr: 'A2')]);
    Navigator.of(tester.element(find.byType(PremiumComparisonDrawer))).pop();
    await tester.pumpAndSettle();
    expect(service.boardCalls, ['en-it', 'en-it']);
    expect(find.text('Unlock A2'), findsNothing);
  });

  testWidgets('switching the learning language reloads the board for the new pair', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, category: 'phonology')]),
      'en-es': courseBoard([courseStep(2, category: 'syntax')], learning: 'es'),
    });
    await pumpScreen(tester, service);
    expect(find.byTooltip('Sounds'), findsOneWidget);

    auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    await tester.pumpAndSettle();
    expect(service.boardCalls, ['en-it', 'en-es']);
    expect(find.byTooltip('Sentences'), findsOneWidget);
    expect(find.byTooltip('Sounds'), findsNothing);
  });

  testWidgets('back on the tab after a language switch elsewhere: only the new pair loads', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, category: 'phonology')]),
      'en-es': courseBoard([courseStep(2, category: 'syntax')], learning: 'es'),
    });
    await pumpScreen(tester, service);
    await pumpScreen(tester, service, isCurrentTab: false);
    auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    await tester.pumpAndSettle();
    expect(service.boardCalls, ['en-it']);

    await pumpScreen(tester, service);
    expect(service.boardCalls, ['en-it', 'en-es']);
    expect(find.byTooltip('Sentences'), findsOneWidget);
  });

  testWidgets('back on the tab with the same pair: the board reloads', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1)]),
    });
    await pumpScreen(tester, service);
    await pumpScreen(tester, service, isCurrentTab: false);
    await pumpScreen(tester, service);
    expect(service.boardCalls, ['en-it', 'en-it']);
  });

  testWidgets('the course was reset in Settings: the board on screen loads again', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 2)]),
    });
    await pumpScreen(tester, service);
    expect(service.boardCalls, ['en-it']);
    service.boards['en-it'] = courseBoard([courseStep(1)]);
    CourseResetSignal.instance.fire();
    await tester.pumpAndSettle();
    expect(service.boardCalls, ['en-it', 'en-it']);
  });

  testWidgets('after a reset the board shows the first level with its first stop current', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 2),
        courseStep(2, cefr: 'B1'),
      ]),
    });
    await pumpScreen(tester, service);
    expect(find.byKey(ValueKey(CoursePathStrip.stopKey('B1-0'))), findsOneWidget, reason: 'on B1');
    service.boards['en-it'] = courseBoard([courseStep(1), courseStep(2, cefr: 'B1')]);
    CourseResetSignal.instance.fire();
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey(CoursePathStrip.stopKey('A1-0'))), findsOneWidget);
    expect(find.byKey(ValueKey(CoursePathStrip.stopKey('B1-0'))), findsNothing);
  });

  testWidgets(
      "signed out on another tab, another user with the same pair signs in: never the previous user's board",
      (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1, due: true, title: 'First user card')]),
    });
    await pumpScreen(tester, service);
    expect(find.text('Review 1 card'), findsOneWidget);

    await pumpScreen(tester, service, isCurrentTab: false);
    auth.debugSetCurrentUserForTest(null);
    await tester.pumpAndSettle();
    expect(find.text('Review 1 card'), findsNothing, reason: 'signed out: the board is gone');
    auth.debugSetCurrentUserForTest(_user(id: 8));
    await tester.pump(); // off the tab: the skeleton until the tab is shown (it pulses, never settles)
    expect(find.text('Review 1 card'), findsNothing);
    expect(service.boardCalls, ['en-it'], reason: 'nothing loads off the tab');

    service.boardError = NetworkException('offline');
    await pumpScreen(tester, service);
    expect(find.text('Review 1 card'), findsNothing);
    expect(find.text('First user card'), findsNothing);
    expect(find.byKey(ValueKey(CourseGooseStep.dueKey('A1-0'))), findsNothing);
    expect(find.byKey(const ValueKey(CourseScreen.failedKey)), findsOneWidget);
  });

  testWidgets('another user signing in while the tab is shown: the board loads again for them', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1, due: true)]),
    });
    await pumpScreen(tester, service);
    expect(find.text('Review 1 card'), findsOneWidget);

    service.holdBoard('en', 'it');
    auth.debugSetCurrentUserForTest(_user(id: 8));
    await tester.pump();
    await tester.pump();
    expect(find.text('Review 1 card'), findsNothing);
    expect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)), findsOneWidget);
    service.releaseBoard('en', 'it', courseBoard([courseStep(1)]));
    await tester.pumpAndSettle();
    expect(service.boardCalls, ['en-it', 'en-it']);
  });

  testWidgets('signed in without a language pair: a prompt to pick one', (tester) async {
    auth.debugSetCurrentUserForTest(_user(learning: ''));
    final service = FakeCourseService();
    await pumpScreen(tester, service);
    expect(find.byKey(const ValueKey(CourseScreen.noPairKey)), findsOneWidget);
    expect(find.text('Please select native and learning language'), findsOneWidget);
    expect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)), findsNothing);
    expect(service.boardCalls, isEmpty);
  });

  testWidgets('scrollToTop returns the course list to the start', (tester) async {
    final key = GlobalKey<CourseScreenState>();
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([for (var i = 1; i <= 40; i++) courseStep(i, category: 'c${i ~/ 4}')]),
    });
    LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
    await pumpLocalizedApp(
      tester,
      CourseScreen(key: key, service: service),
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
      size: const Size(420, 520),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(const ValueKey<String>(CourseScreen.listKey));
    final controller = tester.widget<SingleChildScrollView>(list).controller!;
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
    key.currentState!.scrollToTop();
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });

  testWidgets('the hub: one today card, the path with New, Review and Practice in its band; then the bins',
      (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1), courseStep(2), courseStep(3), courseStep(4, hasCard: false)]),
    }));
    final card = find.byKey(const ValueKey<String>(CoursePathStrip.stripKey));
    final bins = tester.getRect(find.byKey(LearnHubLayout.binsCardKey));
    expect(tester.getRect(card).bottom, lessThan(bins.top));
    expect(find.byKey(const ValueKey<String>(CourseLessonStartCard.cardKey)), findsNothing, reason: 'one card');
    for (final lesson in [_learnStart, _reviewMini, _practiceMini]) {
      expect(find.descendant(of: card, matching: lesson), findsOneWidget);
    }
    expect(find.byKey(const ValueKey<String>(CoursePathStrip.learnKey)), findsOneWidget,
        reason: 'nothing due: New is the main button');
    expect(find.descendant(of: card, matching: find.text('Learn 2 new')), findsOneWidget,
        reason: 'fewer than four new cards: those');
    expect(_enabled(tester, _learnStart), isTrue);
    expect(find.text('Nothing due'), findsOneWidget);
    expect(_enabled(tester, _reviewMini), isFalse);
    expect(find.text('1 card to practice'), findsOneWidget);
    expect(_enabled(tester, _practiceMini), isTrue);
  });

  testWidgets('cards due: Review is the main button, New moves to the band', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1, due: true), courseStep(2), courseStep(3)]),
    }));
    expect(find.byKey(const ValueKey<String>(CoursePathStrip.reviewKey)), findsOneWidget);
    expect(find.text('Review 1 card'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>(CoursePathStrip.learnKey)), findsNothing);
    expect(find.byKey(const ValueKey<String>(CoursePathStrip.learnCellKey)), findsOneWidget);
    expect(_enabled(tester, _learnStart), isTrue);
    expect(_enabled(tester, _practiceMini), isFalse, reason: 'the only card in the deck is due: Review asks it');
  });

  testWidgets('Practice is on with a card still being learned (in the deck, not due)', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 1, due: true),
        courseStep(2, inDeck: true, bin: 1),
        courseStep(3),
      ]),
    }));
    expect(_enabled(tester, _practiceMini), isTrue);
  });

  testWidgets('a new learner (nothing in the deck, nothing due): New alone, no Review or Practice', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1), courseStep(2)]),
    }));
    expect(find.byKey(const ValueKey<String>(CoursePathStrip.learnKey)), findsOneWidget);
    expect(_reviewMini, findsNothing);
    expect(_practiceMini, findsNothing);
  });

  testWidgets('nothing new but cards coming soon, nothing due, an empty deck: New off, and why', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, hasCard: false)]),
    }));
    expect(find.text('The next cards are coming soon'), findsOneWidget);
    expect(find.text('Learn 4 new'), findsNothing);
    expect(find.text('Learn 1 new'), findsNothing);
    expect(find.byKey(const ValueKey<String>(CoursePathStrip.stripKey)), findsNothing,
        reason: 'no stop to show: the Learn tab card instead');
    expect(_enabled(tester, _inStart('learn-hub-learn-start')), isFalse);
    expect(_inStart('learn-hub-review'), findsNothing, reason: 'nothing learned: no Review or Practice');
    expect(_inStart('learn-hub-practice'), findsNothing);
  });

  testWidgets('every card in the deck: New says so', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 2, due: true)]),
    }));
    expect(find.text('All cards added'), findsOneWidget);
    expect(find.textContaining('new'), findsNothing, reason: 'a disabled New has no count in its title');
    expect(_enabled(tester, _learnStart), isFalse);
    expect(_enabled(tester, _reviewMini), isTrue);
  });

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Lets the lesson's way to the outbox (device storage) finish.
  Future<void> letItRecord(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  testWidgets('New: four cards discovered and asked in the lesson carousel, one lesson, its report, the board after',
      (tester) async {
    final completions = LessonCompletionNotifier();
    addTearDown(completions.dispose);
    var completed = 0;
    completions.addListener(() => completed++);
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([for (var id = 21; id <= 27; id++) courseStep(id)]),
      },
      cards: {for (var id = 21; id <= 27; id++) id: ruleFirstCard(id: id, title: 'Rule $id')},
    );
    await pumpScreen(tester, service, completions: completions);

    await tapAndSettle(tester, _learnStart);
    expect(service.reviewCalls.single['card_ids'], [21, 22, 23, 24]);
    expect(find.byType(ExerciseCarouselWidget), findsOneWidget, reason: "the Learn tab's lesson carousel");
    expect(find.textContaining('Grammar card (1/8)'), findsOneWidget);

    for (var i = 0; i < 4; i++) {
      await tapAndSettle(tester, find.text('Next'));
    }
    for (var i = 0; i < 4; i++) {
      await tapAndSettle(tester, find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))));
      await tapAndSettle(
          tester,
          find.descendant(
              of: find.byKey(const ValueKey(TheoryQuestionExerciseWidget.nextKey)), matching: find.bySubtype<FilledButton>()));
    }

    expect(find.byType(LessonReportCardWidget), findsOneWidget);
    expect(find.text('Rule 21'), findsOneWidget, reason: 'the report lists the theory cards');
    await letItRecord(tester);
    expect(sent, hasLength(1));
    expect(sent.single.kind, 'new');
    expect(sent.single.nativeLanguage, 'en');
    expect(sent.single.theoryExercises, hasLength(8));
    expect(completed, 1, reason: 'Profile hears of the lesson');
    expect(service.boardCalls, ['en-it']);

    service.boards['en-it'] = courseBoard([
      courseStep(21, inDeck: true, bin: 1),
      courseStep(22, inDeck: true, bin: 1),
      courseStep(23, inDeck: true, bin: 1),
      courseStep(24, inDeck: true, bin: 1),
      courseStep(25),
      courseStep(26),
      courseStep(27),
    ]);
    await tapAndSettle(tester, find.text('Finish lesson'));
    await letItRecord(tester);
    expect(find.byType(LessonReportCardWidget), findsNothing);
    expect(service.boardCalls, ['en-it', 'en-it']);
    await openBoard(tester);
    expect(find.text('4/7'), findsOneWidget, reason: 'the stop after the lesson');
    expect(sent, hasLength(1), reason: 'one completion per lesson');
  });

  testWidgets('Review asks the due cards as a learned lesson', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(12, inDeck: true, bin: 2, due: true)]),
      },
      due: [questionFirstCard()],
    );
    await pumpScreen(tester, service);

    await tapAndSettle(tester, _reviewMini);
    expect(service.reviewCalls.single['due_only'], isTrue);
    expect(find.textContaining('Grammar question (1/1)'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))));
    await tapAndSettle(tester, find.text('Next'));
    expect(find.byType(LessonReportCardWidget), findsOneWidget);
    await letItRecord(tester);
    expect(sent.single.kind, 'learned');
    expect(sent.single.theoryExercises.single['theory_card_id'], 12);
  });

  testWidgets('Practice asks cards of the deck as a practice lesson, which ends with its last question',
      (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(12, inDeck: true, bin: 2), courseStep(13, inDeck: true, bin: 3)]),
      },
      cards: {12: questionFirstCard(), 13: questionFirstCard(id: 13)},
    );
    await pumpScreen(tester, service);

    await tapAndSettle(tester, _practiceMini);
    expect((service.reviewCalls.single['card_ids']! as List).toSet(), {12, 13});
    for (var i = 0; i < 2; i++) {
      await tapAndSettle(tester, find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))));
      await tapAndSettle(tester, find.text('Next'));
    }
    expect(find.byType(LessonReportCardWidget), findsOneWidget);
    await letItRecord(tester);
    expect(sent.single.kind, 'practice');
    expect(sent.single.theoryExercises, hasLength(2));
  });

  testWidgets('a review with nothing due on the server after all: no lesson, a note, the board again', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(12, inDeck: true, bin: 2, due: true)]),
    });
    await pumpScreen(tester, service);
    await tapAndSettle(tester, _reviewMini);
    expect(find.byType(ExerciseCarouselWidget), findsNothing);
    expect(find.text('Nothing due right now.'), findsOneWidget);
    expect(service.boardCalls, ['en-it', 'en-it']);
  });

  testWidgets('leaving a lesson with answers asks; Save sends them and the board reloads', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(21), courseStep(22)]),
      },
      cards: {21: ruleFirstCard(id: 21), 22: ruleFirstCard(id: 22)},
    );
    await pumpScreen(tester, service);
    await tapAndSettle(tester, _learnStart);
    await tapAndSettle(tester, find.text('Next'));
    await tapAndSettle(tester, find.byTooltip('Dismiss lesson'));
    expect(find.text('Leave Lesson?'), findsOneWidget);
    await tester.tap(find.text('Save Progress'));
    await letItRecord(tester);
    expect(find.byType(ExerciseCarouselWidget), findsNothing);
    expect(sent.single.kind, 'new');
    expect(sent.single.theoryExercises.single['exercise_type'], 'theory_discovery');
    expect(service.boardCalls, ['en-it', 'en-it']);
  });

  testWidgets('the Next chip starts the New lesson of the current stop', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(21), courseStep(22), courseStep(23), courseStep(24)]),
      },
      cards: {for (final id in [21, 22, 23, 24]) id: ruleFirstCard(id: id, title: 'Rule $id')},
    );
    await pumpScreen(tester, service);

    await openBoard(tester);
    expect(find.text('4 new cards'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey(CourseGooseStep.continueKey)));
    expect(pageGone(), findsNothing);
    expect(service.reviewCalls.single['card_ids'], [21, 22, 23, 24]);
    expect(find.byKey(const ValueKey<String>(CourseScreen.lessonKey)), findsOneWidget);
    expect(find.byType(TheoryCardPreview), findsNothing);
  });

  testWidgets('Save closes the lesson at once; the board reloads after the send', (tester) async {
    final gate = Completer<void>();
    LessonService.send = (lesson) async {
      sent.add(lesson);
      await gate.future;
    };
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(21), courseStep(22)]),
      },
      cards: {21: ruleFirstCard(id: 21), 22: ruleFirstCard(id: 22)},
    );
    await pumpScreen(tester, service);
    await tapAndSettle(tester, _learnStart);
    await tapAndSettle(tester, find.text('Next'));
    await tapAndSettle(tester, find.byTooltip('Dismiss lesson'));
    await tester.tap(find.text('Save Progress'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ExerciseCarouselWidget), findsNothing, reason: 'closed while the send is pending');
    expect(service.boardCalls, ['en-it'], reason: 'the board waits for the send');
    gate.complete();
    await letItRecord(tester);
    expect(sent.single.kind, 'new');
    expect(service.boardCalls, ['en-it', 'en-it']);
  });

  group('a new course is ready', () {
    late FakeCourseService service;
    setUp(() => service = FakeCourseService(boards: {
          'en-it': courseBoard([courseStep(1, inDeck: true, bin: 2)]),
        })
          ..newCourse = 2);

    testWidgets('Later: nothing changes, and the message shows once per new course', (tester) async {
      await pumpScreen(tester, service);
      expect(find.textContaining('course is ready'), findsOneWidget);
      expect(find.textContaining('resets your Theory progress; your vocabulary stays'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey(NewCourseSheet.laterKey)));
      await tester.pumpAndSettle();
      expect(service.resetCalls, isEmpty);

      await pumpScreen(tester, service, isCurrentTab: false);
      await pumpScreen(tester, service);
      expect(find.byType(NewCourseSheet), findsNothing);

      service.newCourse = 3; // another one
      await pumpScreen(tester, service, isCurrentTab: false);
      await pumpScreen(tester, service);
      expect(find.byType(NewCourseSheet), findsOneWidget);
    });

    testWidgets('Start: the course starts over in the new one and its board loads', (tester) async {
      await pumpScreen(tester, service);
      service.boardCalls.clear();
      await tester.tap(find.byKey(const ValueKey(NewCourseSheet.startKey)));
      await letItRecord(tester);
      await tester.pumpAndSettle();
      expect(service.resetCalls, ['en-it new']);
      expect(service.boardCalls, ['en-it', 'en-it'], reason: 'the old cards, then the new board');
      expect(find.text('New course started.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('not started: it says so and the board stays', (tester) async {
      service.resetError = Exception('offline');
      await pumpScreen(tester, service);
      await tester.tap(find.byKey(const ValueKey(NewCourseSheet.startKey)));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't start the new course. Try again."), findsOneWidget);
      expect(find.byType(LeitnerDistributionCard), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('off the tab: no message until it is shown', (tester) async {
      await pumpScreen(tester, service, isCurrentTab: false, settle: false);
      await tester.pump();
      expect(find.byType(NewCourseSheet), findsNothing);
      await pumpScreen(tester, service);
      expect(find.byType(NewCourseSheet), findsOneWidget);
    });
  });

  testWidgets('the course reset in Settings closes the open lesson without keeping its answers', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(21), courseStep(22)]),
      },
      cards: {21: ruleFirstCard(id: 21), 22: ruleFirstCard(id: 22)},
    );
    await pumpScreen(tester, service);
    await tapAndSettle(tester, _learnStart);
    await tapAndSettle(tester, find.text('Next'));
    expect(find.byType(ExerciseCarouselWidget), findsOneWidget);

    CourseResetSignal.instance.fire(userId: 7, nativeLanguage: 'en', learningLanguage: 'it');
    await letItRecord(tester);

    expect(find.byType(ExerciseCarouselWidget), findsNothing);
    expect(sent, isEmpty, reason: 'nothing of the lesson is sent');
    expect(await tester.runAsync(LessonOutboxStore.pending), isEmpty);
    expect(service.boardCalls, ['en-it', 'en-it'], reason: 'the board loads again');
  });

  testWidgets('a reset of another pair leaves the open lesson alone', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(21), courseStep(22)]),
      },
      cards: {21: ruleFirstCard(id: 21), 22: ruleFirstCard(id: 22)},
    );
    await pumpScreen(tester, service);
    await tapAndSettle(tester, _learnStart);
    CourseResetSignal.instance.fire(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr');
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseCarouselWidget), findsOneWidget);
  });

  testWidgets('a lesson left before any answer just closes', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(21)]),
      },
      cards: {21: ruleFirstCard(id: 21)},
    );
    await pumpScreen(tester, service);
    await tapAndSettle(tester, _learnStart);
    await tapAndSettle(tester, find.byTooltip('Dismiss lesson'));
    expect(find.text('Leave Lesson?'), findsNothing);
    expect(find.byType(ExerciseCarouselWidget), findsNothing);
    expect(sent, isEmpty);
  });

  testWidgets('a card of a stop shows to read, front and back, and records nothing', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(11)]),
      },
      cards: {11: ruleFirstCard()},
    );
    await pumpScreen(tester, service);
    await openBoard(tester);

    await tapAndSettle(tester, find.byKey(ValueKey(CourseGooseStep.stepKey('A1-0'))));
    await tapAndSettle(tester, find.byKey(ValueKey(CourseStopSheet.cardKey(11))));
    expect(find.byType(TheoryCardPreview), findsOneWidget);
    expect(find.byType(TheoryFlipCard), findsOneWidget);
    expect(find.text('lo before z'), findsWidgets);
    expect(find.byKey(const ValueKey(TheoryFlipCard.questionKey)), findsNothing, reason: 'no question, no Add');
    await tapAndSettle(tester, find.byType(TheoryFlipCard));
    expect(find.text('Lo zaino è pesante.'), findsOneWidget, reason: 'the back: the examples');

    expect(find.byKey(const ValueKey(CourseScreen.boardKey)), findsOneWidget, reason: 'in place, over the board');
    expect(find.byType(TheoryCardOverlay), findsOneWidget, reason: 'over the dimmed board');
    await closeCard(tester);
    expect(find.byType(TheoryCardPreview), findsNothing);
    expect(find.byKey(const ValueKey(CourseStopSheet.sheetKey)), findsOneWidget, reason: 'back on the stop');
    expect(service.reviewCalls, isEmpty);
    expect(sent, isEmpty);
    expect(service.boardCalls, ['en-it'], reason: 'nothing changed');
  });

  testWidgets('a card whose content is not there: coming soon, no spinner', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(11)]),
    });
    await pumpScreen(tester, service);
    await openBoard(tester);
    await tapAndSettle(tester, find.byKey(ValueKey(CourseGooseStep.stepKey('A1-0'))));
    await tapAndSettle(tester, find.byKey(ValueKey(CourseStopSheet.cardKey(11))));
    expect(find.byKey(const ValueKey(TheoryCardPreview.unavailableKey)), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a learn stop lists its cards; Learn on the current stop starts its New lesson', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([
          courseStep(1, inDeck: true, bin: 1, title: 'Added card'),
          courseStep(2, title: 'New card'),
          courseStep(3, hasCard: false, title: 'Soon card'),
          courseStep(4, category: 'syntax', title: 'Later card'),
          courseStep(5, category: 'syntax'),
          courseStep(6, category: 'syntax'),
        ]),
      },
      cards: {2: ruleFirstCard(id: 2), 4: ruleFirstCard(id: 4)},
    );
    await pumpScreen(tester, service);

    await openBoard(tester);
    // The stop after the current one waits for it.
    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey('A1-1'))));
    await tester.pump();
    expect(find.byKey(const ValueKey(CourseStopSheet.sheetKey)), findsNothing);
    expect(find.text('Finish the stops before this one first.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    await tapAndSettle(tester, find.byKey(ValueKey(CourseGooseStep.stepKey('A1-0'))));
    expect(find.text('Added card'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(ValueKey(CourseStopSheet.cardKey(1))), matching: find.byIcon(Icons.check_circle_rounded)),
        findsOneWidget);
    expect(find.text('Soon card'), findsOneWidget);
    expect(find.text('Coming soon'), findsOneWidget);
    expect(find.text('1 of 3 cards added'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const ValueKey(CourseStopSheet.learnKey)));
    expect(find.byKey(const ValueKey(CourseStopSheet.sheetKey)), findsNothing);
    expect(service.reviewCalls.single['card_ids'], [2], reason: 'the rest of the stop, not the next stop');
    expect(pageGone(), findsNothing, reason: 'the lesson runs on the tab');
    expect(find.byKey(const ValueKey<String>(CourseScreen.lessonKey)), findsOneWidget);
  });

  testWidgets('no practice stops: after done stops the Next chip and New learn the next stop; Practice asks the deck',
      (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([
          for (var id = 1; id <= 15; id++)
            courseStep(id,
                category: ['morphology', 'syntax', 'phonology', 'pragmatics', 'lexicon_semantics'][(id - 1) ~/ 3],
                inDeck: id <= 9,
                bin: id <= 9 ? 1 : 0),
        ]),
      },
      cards: {for (var id = 1; id <= 15; id++) id: questionFirstCard(id: id)},
    );
    await pumpScreen(tester, service);

    expect(find.text('Practice first, then new cards'), findsNothing);
    expect(_enabled(tester, _learnStart), isTrue);
    await openBoard(tester);
    expect(find.descendant(of: pageGone(), matching: find.byIcon(Icons.shuffle_rounded)), findsNothing,
        reason: 'no practice stop on the board');
    expect(find.text('3 new cards'), findsOneWidget, reason: 'the Next chip of A1-3');

    // The stop after the current one is locked.
    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey('A1-4'))));
    await tester.pump();
    expect(service.reviewCalls, isEmpty);
    expect(find.text('Finish the stops before this one first.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    await tapAndSettle(tester, find.byKey(const ValueKey(CourseGooseStep.continueKey)));
    expect(pageGone(), findsNothing);
    expect(service.reviewCalls.single['card_ids'], [10, 11, 12]);
  });

  testWidgets('the start card\'s Practice asks cards of the deck, whatever the current stop', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([
          for (var id = 1; id <= 15; id++)
            courseStep(id,
                category: ['morphology', 'syntax', 'phonology', 'pragmatics', 'lexicon_semantics'][(id - 1) ~/ 3],
                inDeck: id <= 9,
                bin: id <= 9 ? 1 : 0),
        ]),
      },
      cards: {for (var id = 1; id <= 15; id++) id: questionFirstCard(id: id)},
    );
    await pumpScreen(tester, service);
    await tapAndSettle(tester, _practiceMini);
    final asked = (service.reviewCalls.single['card_ids']! as List).cast<int>();
    expect(asked.every((id) => id <= 9), isTrue, reason: 'cards of the deck only');
    expect(asked, isNotEmpty);
  });

  testWidgets('signed out mid-lesson: the lesson closes and its answers are kept', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(21), courseStep(22)]),
      },
      cards: {21: ruleFirstCard(id: 21), 22: ruleFirstCard(id: 22)},
    );
    LessonService.send = (_) async => throw NetworkException('offline');
    await pumpScreen(tester, service);
    await tapAndSettle(tester, _learnStart);
    await tapAndSettle(tester, find.text('Next'));
    auth.debugSetCurrentUserForTest(null);
    await letItRecord(tester);
    expect(find.byType(ExerciseCarouselWidget), findsNothing);
    final waiting = await tester.runAsync(LessonOutboxStore.pending);
    expect(waiting!.single.theoryExercises, hasLength(1));
  });

  group('the kept board follows a lesson', () {
    /// What today's lessons are made of: the new cards, the deck, and how many are due.
    String offered(WidgetTester tester) {
      final counts = tester.widget<CoursePathStrip>(find.byType(CoursePathStrip)).counts;
      return 'new ${counts.newCardIds}, deck ${counts.deckCardIds}, due ${counts.dueCount}';
    }

    Future<void> finishLesson(WidgetTester tester, {required bool discover}) async {
      if (discover) await tapAndSettle(tester, find.text('Next'));
      await tapAndSettle(tester, find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))));
      await tapAndSettle(tester, find.text('Next'));
      await letItRecord(tester);
      await tapAndSettle(tester, find.text('Finish lesson'));
      await letItRecord(tester);
      expect(find.byKey(const ValueKey<String>(CourseScreen.lessonKey)), findsNothing);
    }

    testWidgets('without a connection: its cards are not offered again, nor after a restart', (tester) async {
      LessonService.send = (_) async => throw NetworkException('offline');
      await ApiResponseCache.instance.set('course_board_en_it', 7, _boardJson());
      final service = CourseService(transport: _Api());
      await pumpScreen(tester, service);
      expect(offered(tester), 'new [21], deck [12], due 1');

      await tapAndSettle(tester, _learnStart);
      await finishLesson(tester, discover: true);
      expect(offered(tester), 'new [], deck [12, 21], due 1');
      await tapAndSettle(tester, _reviewMini);
      await finishLesson(tester, discover: false);
      expect(offered(tester), 'new [], deck [12, 21], due 0');

      await tester.pumpWidget(const SizedBox());
      await pumpScreen(tester, service);
      expect(offered(tester), 'new [], deck [12, 21], due 0');
      expect(await LessonOutboxStore.pending(), hasLength(2));
    });

    testWidgets('online, the board is not fetched while the API refuses the lesson; once taken, it is, once',
        (tester) async {
      LessonService.send = (_) async => throw ServerException('no', 500);
      final api = _Api()..board = _boardJson();
      final service = CourseService(transport: api);
      await pumpScreen(tester, service);
      expect(api.boardGets, 1);
      await tapAndSettle(tester, _learnStart);
      await finishLesson(tester, discover: true);
      expect(offered(tester), 'new [], deck [12, 21], due 1');
      await pumpScreen(tester, service, isCurrentTab: false);
      await pumpScreen(tester, service);
      expect(offered(tester), 'new [], deck [12, 21], due 1');
      expect(api.boardGets, 1);

      LessonService.send = (lesson) async => sent.add(lesson);
      api.board = _boardJson(learned: true);
      await pumpScreen(tester, service, isCurrentTab: false);
      await pumpScreen(tester, service);
      expect(sent, hasLength(1));
      expect(api.boardGets, 2);

      // A lesson that goes out at once: the API's board after it, with one request.
      api.board = _boardJson(learned: true, reviewed: true);
      await tapAndSettle(tester, _reviewMini);
      await finishLesson(tester, discover: false);
      expect(sent, hasLength(2));
      expect(api.boardGets, 3);
      expect(offered(tester), 'new [], deck [12, 21], due 0');
    });

    testWidgets('a lesson cut off by another language is written to its own pair; by another user, nowhere',
        (tester) async {
      final service = FakeCourseService(
        boards: {
          'en-it': courseBoard([courseStep(21)]),
          'en-es': courseBoard([courseStep(21)], learning: 'es'),
        },
        cards: {21: ruleFirstCard(id: 21)},
      );
      await pumpScreen(tester, service);
      Future<void> cutOffBy(User? user) async {
        await tapAndSettle(tester, _learnStart);
        await tapAndSettle(tester, find.text('Next'));
        auth.debugSetCurrentUserForTest(user);
        await letItRecord(tester);
        expect(find.byType(ExerciseCarouselWidget), findsNothing);
      }

      await cutOffBy(_user(learning: 'es'));
      final patch = service.patchCalls.single;
      expect((patch.userId, patch.pair), (7, 'en-it'));
      expect(patch.learned, {21});
      await cutOffBy(_user(id: 8));
      await cutOffBy(null);
      expect(service.patchCalls, hasLength(1));
    });
  });

  testWidgets('the bins count the theory cards', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 1),
        courseStep(2, inDeck: true, bin: 2, due: true),
        courseStep(3),
        courseStep(4, hasCard: false),
      ]),
    }));
    final chart = tester.widget<LeitnerDistributionCard>(find.byType(LeitnerDistributionCard));
    expect([for (final b in chart.distribution.distribution.take(3)) b.count], [1, 1, 1]);
  });

  FakeCourseService lockedStopService() => FakeCourseService(
        boards: {
          'en-it': courseBoard([
            courseStep(1, title: 'Open card'),
            courseStep(2),
            courseStep(3),
            courseStep(4, category: 'syntax', title: 'Later card'),
            courseStep(5, category: 'syntax'),
            courseStep(6, category: 'syntax', inDeck: true, bin: 2, title: 'Learned before'),
          ]),
        },
        cards: {1: ruleFirstCard(id: 1)},
      );

  testWidgets('New lists only the cards the path opens', (tester) async {
    await pumpScreen(tester, lockedStopService());
    await tapAndSettle(tester, find.byKey(LeitnerDistributionCard.binKey(0)));
    expect(find.byKey(LeitnerBinSheet.sheetKey), findsOneWidget);
    expect(find.byKey(const ValueKey('course-bin-card-4')), findsNothing, reason: 'its stop is locked');
    await tapAndSettle(tester, find.byKey(const ValueKey('course-bin-card-1')));
    expect(find.byType(TheoryCardPreview), findsOneWidget);
  });

  testWidgets('a learned card of a locked stop shows in its bin, locked, and does not open', (tester) async {
    await pumpScreen(tester, lockedStopService());
    await tapAndSettle(tester, find.byKey(LeitnerDistributionCard.binKey(2)));
    final learned = find.byKey(const ValueKey('course-bin-card-6'));
    expect(find.descendant(of: learned, matching: find.byIcon(Icons.lock_rounded)), findsOneWidget);
    await tapAndSettle(tester, learned);
    expect(find.byType(TheoryCardPreview), findsNothing);
  });

  testWidgets('an empty bin opens nothing', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1)]),
    }));
    await tapAndSettle(tester, find.byKey(LeitnerDistributionCard.binKey(3)));
    expect(find.byKey(LeitnerBinSheet.sheetKey), findsNothing);
  });

  testWidgets('while a lesson is starting the strip opens no board page over it', (tester) async {
    final service = FakeCourseService(
      boards: {'en-it': courseBoard([courseStep(21), courseStep(22), courseStep(23)])},
      cards: {for (final id in [21, 22, 23]) id: ruleFirstCard(id: id, title: 'Rule $id')},
    )..heldReview = Completer<void>();
    await pumpScreen(tester, service);
    await tester.tap(_learnStart);
    await tester.pump();
    expect(service.reviewCalls, hasLength(1), reason: 'the lesson is fetching');

    await tester.tap(_pathTop);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(pageGone(), findsNothing, reason: 'the lesson would start hidden under the page');

    service.heldReview!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>(CourseScreen.lessonKey)), findsOneWidget);
  });

  testWidgets('a double tap on the strip opens one board page', (tester) async {
    final service = FakeCourseService(
      boards: {'en-it': courseBoard([courseStep(21), courseStep(22)])},
      cards: {for (final id in [21, 22]) id: ruleFirstCard(id: id)},
    );
    await pumpScreen(tester, service);
    // Two taps in one frame: the page is not drawn yet to take the second.
    await tester.tap(_pathTop);
    await tester.tap(_pathTop, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(pageGone(), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const ValueKey(CourseGooseStep.continueKey)));
    expect(pageGone(), findsNothing, reason: 'Next closes the only page');
    expect(find.byKey(const ValueKey<String>(CourseScreen.lessonKey)), findsOneWidget);
  });

  testWidgets('the board opens in place, inside the tab, as a lesson does; no page slides in', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(21), courseStep(22)]),
    });
    await pumpScreen(tester, service);
    await openBoard(tester);
    expect(find.byType(ScreenHeader), findsOneWidget, reason: 'the tab header stays');
    expect(
      ModalRoute.of(tester.element(find.byType(InPlacePage))),
      same(ModalRoute.of(tester.element(find.byType(CourseScreen)))),
      reason: 'the same route as the tab: no page pushed',
    );
  });

  testWidgets('a card opened from a bin goes back to the bin when closed', (tester) async {
    final service = FakeCourseService(
      boards: {'en-it': courseBoard([courseStep(1, title: 'Open card')])},
      cards: {1: ruleFirstCard(id: 1)},
    );
    await pumpScreen(tester, service);
    await tapAndSettle(tester, find.byKey(LeitnerDistributionCard.binKey(0)));
    await tapAndSettle(tester, find.byKey(const ValueKey('course-bin-card-1')));
    expect(find.byKey(LeitnerBinSheet.sheetKey), findsNothing, reason: 'the sheet closes for the card');
    expect(find.byKey(const ValueKey(CourseScreen.cardKey)), findsOneWidget);
    await closeCard(tester);
    expect(find.byKey(const ValueKey(CourseScreen.cardKey)), findsNothing);
    expect(find.byKey(LeitnerBinSheet.sheetKey), findsOneWidget, reason: 'back on the bin');
  });

  testWidgets('signed out with the board open: the board goes, and does not come back for the next user',
      (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(21), courseStep(22)]),
    });
    await pumpScreen(tester, service);
    await openBoard(tester);
    auth.debugSetCurrentUserForTest(null);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(CourseScreen.boardKey)), findsNothing);
    auth.debugSetCurrentUserForTest(_user(id: 8));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(CourseScreen.boardKey)), findsNothing);
    expect(find.byKey(const ValueKey(CoursePathStrip.stripKey)), findsOneWidget);
  });
}
