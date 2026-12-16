import 'dart:async';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/screens/course_review_page.dart';
import 'package:archipelago/src/features/course/presentation/screens/course_screen.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_loading_placeholder.dart';
import 'package:archipelago/src/features/course/presentation/widgets/course_review_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_flow.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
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

void main() {
  late AuthProvider auth;
  late List<PendingLesson> sent;

  setUp(() {
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    sent = [];
    AnswerSounds.debugOnPlay = (_) {};
  });
  tearDown(() {
    auth.dispose();
    AnswerSounds.debugOnPlay = null;
  });

  Future<void> pumpScreen(WidgetTester tester, FakeCourseService service,
      {bool settle = true, bool isCurrentTab = true, LessonCompletionNotifier? completions}) async {
    await pumpLocalizedApp(
      tester,
      CourseScreen(
        isCurrentTab: isCurrentTab,
        service: service,
        reviewSender: (lesson) async => sent.add(lesson),
      ),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        if (completions != null) ChangeNotifierProvider<LessonCompletionNotifier>.value(value: completions),
      ],
      size: const Size(420, 1600),
    );
    if (settle) await tester.pumpAndSettle();
  }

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
    expect(find.byKey(ValueKey(CourseGooseStep.binKey(1))), findsOneWidget);
    expect(find.byKey(ValueKey(CourseGooseStep.dueKey(2))), findsOneWidget);
    expect(find.byKey(const ValueKey(CourseGooseStep.continueKey)), findsOneWidget);
    expect(find.text('Card 4'), findsOneWidget);
    expect(find.text('1 card due'), findsOneWidget);
    expect(find.byKey(const ValueKey(CourseReviewCard.startKey)), findsOneWidget);
  });

  testWidgets('while the board loads: the skeleton, no spinner', (tester) async {
    final service = FakeCourseService()..holdBoard('en', 'it');
    await pumpScreen(tester, service, settle: false);
    await tester.pump();

    expect(find.byKey(const ValueKey(CourseLoadingPlaceholder.keyName)), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    service.releaseBoard('en', 'it', courseBoard([courseStep(1)]));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(CourseLoadingPlaceholder.keyName)), findsNothing);
  });

  testWidgets('no cards yet: the course is being prepared', (tester) async {
    await pumpScreen(tester, FakeCourseService());
    expect(find.text('The course for this language is being prepared. Check back soon.'), findsOneWidget);
    expect(find.byKey(const ValueKey(CourseLoadingPlaceholder.keyName)), findsNothing);
  });

  testWidgets('nothing due: a quiet note and no Review button', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1)]),
    }));
    expect(find.text('Nothing due right now.'), findsOneWidget);
    expect(find.byKey(const ValueKey(CourseReviewCard.startKey)), findsNothing);
  });

  testWidgets('only graduated cards due: they are counted and offered in Review', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 8, graduated: true, due: true)]),
    }));
    expect(find.text('1 card due'), findsOneWidget);
    expect(find.byKey(const ValueKey(CourseReviewCard.startKey)), findsOneWidget);
    expect(find.byKey(ValueKey(CourseGooseStep.dueKey(1))), findsOneWidget);
  });

  testWidgets('tapping a square opens its card', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(11)]),
      },
      cards: {11: ruleFirstCard()},
    );
    await pumpScreen(tester, service);

    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey(11))));
    await tester.pumpAndSettle();
    expect(find.byType(TheoryCardPage), findsOneWidget);
    expect(find.byKey(const ValueKey(TheoryCardFront.frontKey)), findsOneWidget);
    expect(find.text('lo before z'), findsOneWidget);
  });

  testWidgets('a card added and closed at once: the board reloads only once its answer was sent',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final original = LessonService.send;
    addTearDown(() => LessonService.send = original);
    final sending = Completer<void>();
    final delivered = <PendingLesson>[];
    LessonService.send = (lesson) async {
      await sending.future;
      delivered.add(lesson);
    };
    final completions = LessonCompletionNotifier();
    addTearDown(completions.dispose);
    var completed = 0;
    completions.addListener(() => completed++);
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(11)]),
      },
      cards: {11: ruleFirstCard(question: false)},
    );
    await pumpScreen(tester, service, completions: completions);

    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey(11))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(TheoryCardFlow.addKey)));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey(TheoryCardFlow.doneKey)));
    await tester.tap(find.byKey(const ValueKey(TheoryCardFlow.doneKey)));
    await tester.pumpAndSettle();
    expect(find.byType(TheoryCardPage), findsNothing);
    expect(service.boardCalls, ['en-it'], reason: 'no refresh while the discovery is on its way');
    expect(completed, 0);

    service.boards['en-it'] = courseBoard([courseStep(11, inDeck: true, bin: 1)]);
    sending.complete();
    await tester.pumpAndSettle();
    expect(delivered.single.theoryExercises.single['exercise_type'], 'theory_discovery');
    expect(service.boardCalls, ['en-it', 'en-it']);
    expect(find.byKey(ValueKey(CourseGooseStep.binKey(11))), findsOneWidget);
    expect(completed, 1, reason: 'Profile and the Learn tab hear of the Course answer');
  });

  testWidgets('a review sent tells the rest of the app a lesson was completed', (tester) async {
    final completions = LessonCompletionNotifier();
    addTearDown(completions.dispose);
    var completed = 0;
    completions.addListener(() => completed++);
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(12, inDeck: true, bin: 2, due: true)]),
      },
      due: [questionFirstCard()],
    );
    await pumpScreen(tester, service, completions: completions);

    await tester.tap(find.byKey(const ValueKey(CourseReviewCard.startKey)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(CourseReviewPage.closeKey)));
    await tester.pumpAndSettle();
    expect(completed, 0, reason: 'nothing answered, nothing sent');

    await tester.tap(find.byKey(const ValueKey(CourseReviewCard.startKey)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(CourseReviewPage.closeKey)));
    await tester.pumpAndSettle();
    expect(sent, hasLength(1));
    expect(completed, 1);
    expect(completions.lastFromCourse, isTrue);
  });

  testWidgets('switching the learning language reloads the board for the new pair', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, title: 'Italian card')]),
      'en-es': courseBoard([courseStep(2, title: 'Spanish card')], learning: 'es'),
    });
    await pumpScreen(tester, service);
    expect(find.text('Italian card'), findsWidgets);

    auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    await tester.pumpAndSettle();
    expect(service.boardCalls, ['en-it', 'en-es']);
    expect(find.text('Spanish card'), findsWidgets);
    expect(find.text('Italian card'), findsNothing);
  });

  testWidgets('review: the due cards one by one, one lesson at the end, then the board refreshes',
      (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([courseStep(12, inDeck: true, bin: 2, due: true)]),
      },
      due: [questionFirstCard()],
    );
    await pumpScreen(tester, service);

    await tester.tap(find.byKey(const ValueKey(CourseReviewCard.startKey)));
    await tester.pumpAndSettle();
    expect(find.byType(CourseReviewPage), findsOneWidget);
    expect(service.reviewCalls.single['due_only'], isTrue);

    await tester.tap(find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey(TheoryCardFlow.doneKey)));
    await tester.tap(find.byKey(const ValueKey(TheoryCardFlow.doneKey)));
    await tester.pumpAndSettle();
    expect(find.text('All reviewed for now.'), findsOneWidget);
    expect(sent, hasLength(1), reason: 'sent as soon as the last card is done');

    await tester.tap(find.byKey(const ValueKey(CourseReviewPage.closeKey)));
    await tester.pumpAndSettle();
    expect(find.byType(CourseReviewPage), findsNothing);
    expect(sent, hasLength(1), reason: 'closing does not send it again');
    expect(sent.single.kind, 'learned');
    expect(sent.single.theoryExercises.single['theory_card_id'], 12);
    expect(sent.single.theoryExercises.single['result'], 'success');
    expect(service.boardCalls, ['en-it', 'en-it']);
  });

  testWidgets('review with nothing due on the server: a quiet nothing-due page', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(12, inDeck: true, bin: 2, due: true)]),
    });
    await pumpScreen(tester, service);

    await tester.tap(find.byKey(const ValueKey(CourseReviewCard.startKey)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(CourseReviewPage.emptyKey)), findsOneWidget);
    expect(find.text('Nothing due right now.'), findsOneWidget);
    expect(find.byType(TheoryQuestionView), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.byKey(const ValueKey(CourseReviewPage.closeKey)));
    await tester.pumpAndSettle();
    expect(service.boardCalls, ['en-it', 'en-it'], reason: 'the due count is fetched again after a review');
  });

  testWidgets('back on the tab after a language switch elsewhere: only the new pair loads', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, title: 'Italian card')]),
      'en-es': courseBoard([courseStep(2, title: 'Spanish card')], learning: 'es'),
    });
    await pumpScreen(tester, service);
    await pumpScreen(tester, service, isCurrentTab: false);
    auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    await tester.pumpAndSettle();
    expect(service.boardCalls, ['en-it']);

    await pumpScreen(tester, service);
    expect(service.boardCalls, ['en-it', 'en-es']);
    expect(find.text('Spanish card'), findsWidgets);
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

  testWidgets(
      "signed out on another tab, another user with the same pair signs in: never the previous user's board",
      (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1, due: true, title: 'First user card')]),
    });
    await pumpScreen(tester, service);
    expect(find.text('1 card due'), findsOneWidget);

    await pumpScreen(tester, service, isCurrentTab: false);
    auth.debugSetCurrentUserForTest(null);
    await tester.pumpAndSettle();
    expect(find.text('1 card due'), findsNothing, reason: 'signed out: the board is gone');
    auth.debugSetCurrentUserForTest(_user(id: 8));
    await tester.pump(); // off the tab: the skeleton until the tab is shown (it pulses, never settles)
    expect(find.text('1 card due'), findsNothing);
    expect(service.boardCalls, ['en-it'], reason: 'nothing loads off the tab');

    service.boardError = NetworkException('offline');
    await pumpScreen(tester, service);
    expect(find.text('1 card due'), findsNothing);
    expect(find.text('First user card'), findsNothing);
    expect(find.byKey(ValueKey(CourseGooseStep.dueKey(1))), findsNothing);
    expect(find.byKey(const ValueKey(CourseScreen.failedKey)), findsOneWidget);
  });

  testWidgets('another user signing in while the tab is shown: the board loads again for them', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1, due: true)]),
    });
    await pumpScreen(tester, service);
    expect(find.text('1 card due'), findsOneWidget);

    service.holdBoard('en', 'it');
    auth.debugSetCurrentUserForTest(_user(id: 8));
    await tester.pump();
    await tester.pump();
    expect(find.text('1 card due'), findsNothing);
    expect(find.byKey(const ValueKey(CourseLoadingPlaceholder.keyName)), findsOneWidget);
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
    expect(find.byKey(const ValueKey(CourseLoadingPlaceholder.keyName)), findsNothing);
    expect(service.boardCalls, isEmpty);
  });

  test('Lithuanian due count uses the CLDR one category (1, 21, 31)', () {
    final l10n = lookupAppLocalizations(const Locale('lt'));
    expect(l10n.courseReviewDueCount(1), '1 kortelė kartoti');
    expect(l10n.courseReviewDueCount(21), '21 kortelė kartoti');
    expect(l10n.courseReviewDueCount(3), '3 kortelės kartoti');
    expect(l10n.courseReviewDueCount(11), '11 kortelių kartoti');
  });

  testWidgets('scrollToTop returns the course list to the start', (tester) async {
    final key = GlobalKey<CourseScreenState>();
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([for (var i = 1; i <= 12; i++) courseStep(i)]),
    });
    await pumpLocalizedApp(
      tester,
      CourseScreen(key: key, service: service),
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
      size: const Size(420, 800),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(const ValueKey<String>(CourseScreen.listKey));
    final controller = tester.widget<ListView>(list).controller!;
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
    key.currentState!.scrollToTop();
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });

  test('a card can be asked question first', () {
    final card = ruleFirstCard().questionFirst();
    expect(card.faceFirst, TheoryFace.question);
    expect(card.id, ruleFirstCard().id);
    expect(card.question?.id, ruleFirstCard().question?.id);
  });
}
