import 'dart:async';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/presentation/screens/course_screen.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_path_strip.dart';
import 'package:archipelago/src/features/course/presentation/widgets/lesson/course_lesson_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_preview.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_connectivity.dart';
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

/// A lesson of the today card, wherever it is: its main button or its cell in the band.
Finder _lesson(String main, String cell) => find.byWidgetPredicate(
      (widget) => widget.key == ValueKey<String>(main) || widget.key == ValueKey<String>(cell),
      description: 'lesson $main / $cell',
    );
final _learnStart = _lesson(CoursePathStrip.learnKey, CoursePathStrip.learnCellKey);
final _reviewMini = _lesson(CoursePathStrip.reviewKey, CoursePathStrip.reviewCellKey);

/// 12 is in the deck, the others are new.
Map<String, dynamic> _cardJson(int id) => id == 12 ? questionFirstJson() : ruleFirstJson(id: id);

/// The API of the Course: [board] as it stands there (null: no connection) and the cards by id.
class _Api implements CourseTransport {
  Map<String, dynamic>? board;
  int boardGets = 0;

  /// The ids of each `POST /course/review`.
  final reviews = <List<int>>[];

  /// While set, every request waits for it.
  Completer<void>? hanging;

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) async {
    if (path == '/course') boardGets++;
    await hanging?.future;
    if (board == null) throw NetworkException('offline');
    return path == '/course' ? board : const <String, dynamic>{};
  }

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    final ids = (body! as Map)['card_ids'] as List<int>;
    reviews.add(ids);
    await hanging?.future;
    if (board == null) throw NetworkException('offline');
    return [for (final id in ids) _cardJson(id)];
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
  late FakeConnectivity connectivity;
  late List<PendingLesson> sent;

  final originalSend = LessonService.send;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugReset();
    connectivity = FakeConnectivity();
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    sent = [];
    LessonService.send = (lesson) async => sent.add(lesson);
    AnswerSounds.debugOnPlay = (_) {};
    mockAudioPlayerChannels();
  });
  tearDown(() {
    auth.dispose();
    connectivity.dispose();
    LessonService.send = originalSend;
    AnswerSounds.debugOnPlay = null;
  });

  Future<void> pumpScreen(WidgetTester tester, CourseService service, {bool isCurrentTab = true}) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
    await pumpLocalizedApp(
      tester,
      CourseScreen(isCurrentTab: isCurrentTab, service: service),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
      ],
      size: const Size(420, 1600),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Lets the lesson's way to the outbox (device storage) finish.
  Future<void> letItRecord(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  /// The bodies of [ids] on the device.
  Future<void> keepCards(List<int> ids) => ApiResponseCache.instance.set('course_cards_en_it', 7, {
        'written_at': DateTime.now().toIso8601String(),
        'cards': {for (final id in ids) '$id': _cardJson(id)},
      });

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
    await keepCards([12, 21]);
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

  testWidgets('the hub fetches the cards of the next lessons ahead, and they start without a connection', (tester) async {
    final api = _Api()..board = _boardJson();
    final service = CourseService(transport: api);
    await pumpScreen(tester, service);
    expect(api.reviews, [
      [21, 12]
    ]);

    api.board = null;
    LessonService.send = (_) async => throw NetworkException('offline');
    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester, service);
    await tapAndSettle(tester, _learnStart);
    await finishLesson(tester, discover: true);
    await tapAndSettle(tester, _reviewMini);
    await finishLesson(tester, discover: false);
    expect(api.reviews, hasLength(1), reason: 'no request for a card since');
  });

  testWidgets('a board shown again asks for no card that is kept', (tester) async {
    final api = _Api()..board = _boardJson();
    final service = CourseService(transport: api);
    await pumpScreen(tester, service);
    await pumpScreen(tester, service, isCurrentTab: false);
    await pumpScreen(tester, service);
    expect(api.boardGets, 2);
    expect(api.reviews, hasLength(1));
  });

  testWidgets('with a connection that hangs a lesson of kept cards starts at once', (tester) async {
    await ApiResponseCache.instance.set('course_board_en_it', 7, _boardJson());
    await keepCards([12, 21]);
    final api = _Api()..hanging = Completer<void>();
    await pumpScreen(tester, CourseService(transport: api));
    expect(api.boardGets, 1, reason: 'still on its way');
    await tapAndSettle(tester, _learnStart);
    expect(find.byType(ExerciseCarouselWidget), findsOneWidget);
    expect(api.reviews, isEmpty);
  });

  testWidgets('after a lesson the API took, its cards are asked again, in one request; the others are not',
      (tester) async {
    final api = _Api()..board = _boardJson();
    await pumpScreen(tester, CourseService(transport: api));
    api.reviews.clear();
    await tapAndSettle(tester, _learnStart);
    api.board = _boardJson(learned: true);
    await finishLesson(tester, discover: true);
    expect(sent, hasLength(1));
    expect(api.reviews, [
      [21]
    ]);
  });

  testWidgets('without a connection a kept card opens to read; one not kept says it did not load', (tester) async {
    await ApiResponseCache.instance.set('course_board_en_it', 7, _boardJson());
    await keepCards([21]);
    await pumpScreen(tester, CourseService(transport: _Api()));
    final failed = find.byKey(const ValueKey<String>(TheoryCardPreview.failedKey));
    Future<void> open(int bin, int id) async {
      await tapAndSettle(tester, find.byKey(LeitnerDistributionCard.binKey(bin)));
      await tapAndSettle(tester, find.byKey(ValueKey<String>(CourseScreen.binCardKey(id))));
    }

    await open(0, 21);
    expect(find.byType(TheoryFlipCard), findsOneWidget);
    expect(failed, findsNothing);

    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester, CourseService(transport: _Api()));
    await open(2, 12);
    expect(find.byType(TheoryFlipCard), findsNothing);
    expect(failed, findsOneWidget);
  });

  group('the connection', () {
    final l10n = AppLocalizationsEn();
    final failed = find.byKey(const ValueKey<String>(CourseScreen.failedKey));

    /// For a hub whose counts pulse, which never settles.
    Future<void> pumpFrames(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    testWidgets('offline with a kept board: the note shows, and New, Review and Practice start', (tester) async {
      connectivity.online = false;
      await ApiResponseCache.instance.set('course_board_en_it', 7, _boardJson(learned: true));
      await keepCards([12, 21]);
      await pumpScreen(tester, CourseService(transport: _Api()));
      expect(find.text(l10n.offlineNote), findsOneWidget);
      final practice = find.byKey(const ValueKey<String>(CoursePathStrip.practiceCellKey));
      for (final start in [_reviewMini, practice]) {
        await tapAndSettle(tester, start);
        expect(find.byType(ExerciseCarouselWidget), findsOneWidget);
        await tapAndSettle(tester, find.byTooltip('Dismiss lesson'));
        expect(find.byType(ExerciseCarouselWidget), findsNothing);
      }

      await tester.pumpWidget(const SizedBox());
      await ApiResponseCache.instance.set('course_board_en_it', 7, _boardJson());
      await pumpScreen(tester, CourseService(transport: _Api()));
      await tapAndSettle(tester, _learnStart);
      expect(find.byType(ExerciseCarouselWidget), findsOneWidget);
    });

    testWidgets('a start without kept cards: offline it needs a connection, online it did not load', (tester) async {
      await ApiResponseCache.instance.set('course_board_en_it', 7, _boardJson());
      await pumpScreen(tester, CourseService(transport: _Api()));
      expect(find.text(l10n.offlineNote), findsNothing);
      await tapAndSettle(tester, _learnStart);
      expect(find.text(l10n.courseLessonLoadFailed), findsOneWidget);
      expect(find.text(l10n.needsConnection), findsNothing);
      await tester.pumpWidget(const SizedBox());

      connectivity.online = false;
      await pumpScreen(tester, CourseService(transport: _Api()));
      await tapAndSettle(tester, _learnStart);
      expect(find.text(l10n.needsConnection), findsOneWidget);
      expect(find.text(l10n.courseLessonLoadFailed), findsNothing);
      expect(find.byType(ExerciseCarouselWidget), findsNothing);
    });

    testWidgets('it comes back: the lesson that waits goes out first, then the board is fetched, once', (tester) async {
      connectivity.online = false;
      LessonService.send = (_) async => throw NetworkException('offline');
      await ApiResponseCache.instance.set('course_board_en_it', 7, _boardJson());
      await keepCards([12, 21]);
      final api = _Api();
      await pumpScreen(tester, CourseService(transport: api));
      await tapAndSettle(tester, _learnStart);
      await finishLesson(tester, discover: true);
      expect(api.boardGets, 1, reason: 'the load at the start; none while the lesson waits');

      api.board = _boardJson(learned: true, reviewed: true);
      LessonService.send = (lesson) async {
        expect(api.boardGets, 1);
        sent.add(lesson);
      };
      connectivity.online = true;
      await letItRecord(tester);
      expect(sent, hasLength(1));
      expect(api.boardGets, 2);
      expect(offered(tester), 'new [], deck [12, 21], due 0');
      expect(find.text(l10n.offlineNote), findsNothing);

      connectivity.online = true; // told again, online all along
      await letItRecord(tester);
      expect(api.boardGets, 2);
    });

    testWidgets('it comes back during a lesson, or with another tab shown: no fetch', (tester) async {
      final api = _Api()..board = _boardJson();
      final service = CourseService(transport: api);
      Future<void> offAndOn() async {
        connectivity.online = false;
        await tester.pumpAndSettle();
        connectivity.online = true;
        await letItRecord(tester);
      }

      await pumpScreen(tester, service);
      await tapAndSettle(tester, _learnStart);
      await offAndOn();
      expect(api.boardGets, 1);
      await tapAndSettle(tester, find.byTooltip('Dismiss lesson'));
      await pumpScreen(tester, service, isCurrentTab: false);
      await offAndOn();
      expect(api.boardGets, 1);
    });

    testWidgets('offline with nothing kept: it needs a connection; once back the board loads by itself',
        (tester) async {
      connectivity.online = false;
      final api = _Api();
      await pumpScreen(tester, CourseService(transport: api));
      expect(find.text(l10n.offlineNote), findsOneWidget);
      expect(find.descendant(of: failed, matching: find.text(l10n.needsConnection)), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsNothing);

      api.board = _boardJson();
      connectivity.online = true;
      await letItRecord(tester);
      expect(failed, findsNothing);
      expect(offered(tester), 'new [21], deck [12], due 1');
    });

    testWidgets('lost while the first board loads: no skeleton until the request gives up', (tester) async {
      final api = _Api()..hanging = Completer<void>();
      await pumpLocalizedApp(
        tester,
        CourseScreen(service: CourseService(transport: api)),
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
        ],
      );
      await pumpFrames(tester);
      final skeleton = find.byKey(const ValueKey<String>(LearnHubLoadingPlaceholder.keyName));
      expect(skeleton, findsOneWidget);
      connectivity.online = false;
      await tester.pump();
      expect(skeleton, findsNothing);
      expect(find.text(l10n.needsConnection), findsOneWidget);
    });

    testWidgets('the send of a lesson hangs: the next one starts at once from the board with that lesson in it',
        (tester) async {
      final hanging = Completer<void>();
      LessonService.send = (lesson) async {
        await hanging.future;
        sent.add(lesson);
      };
      final api = _Api()..board = _boardJson();
      await pumpScreen(tester, CourseService(transport: api));
      await tapAndSettle(tester, _learnStart);
      await tapAndSettle(tester, find.text('Next'));
      await tapAndSettle(tester, find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))));
      await tapAndSettle(tester, find.text('Next'));
      await tester.tap(find.text('Finish lesson'));
      await pumpFrames(tester);
      expect(find.byKey(const ValueKey<String>(CourseScreen.lessonKey)), findsNothing);
      expect(offered(tester), 'new [], deck [12, 21], due 1');

      await tester.tap(_reviewMini);
      await pumpFrames(tester);
      List<int?> asked() => [
            for (final exercise
                in tester.widget<CourseLessonView>(find.byType(CourseLessonView)).controller.exercises)
              exercise.theoryCard?.id,
          ];
      expect(asked(), [12]);
      expect(sent, isEmpty);
      expect(api.boardGets, 1);

      // The board that comes during the lesson leaves it as it is.
      api.board = _boardJson(learned: true);
      hanging.complete();
      await letItRecord(tester);
      expect(api.boardGets, 2);
      expect(asked(), [12]);
      api.board = _boardJson(learned: true, reviewed: true);
      await finishLesson(tester, discover: false);
      expect(sent, hasLength(2));
      expect(api.boardGets, 3);
      expect(offered(tester), 'new [], deck [12, 21], due 0');
    });

    testWidgets('two lessons end while the first hangs: the board is fetched once for both', (tester) async {
      final hanging = Completer<void>();
      LessonService.send = (lesson) async {
        await hanging.future;
        sent.add(lesson);
      };
      final api = _Api()..board = _boardJson();
      await pumpScreen(tester, CourseService(transport: api));
      for (final (start, discover) in [(_learnStart, true), (_reviewMini, false)]) {
        await tester.tap(start);
        await pumpFrames(tester);
        for (final step in [
          if (discover) find.text('Next'),
          find.byKey(ValueKey(TheoryQuestionView.choiceKey('b'))),
          find.text('Next'),
          find.text('Finish lesson'),
        ]) {
          await tester.tap(step);
          await pumpFrames(tester);
        }
      }
      expect(offered(tester), 'new [], deck [12, 21], due 0');
      expect(api.boardGets, 1);

      api.board = _boardJson(learned: true, reviewed: true);
      hanging.complete();
      await letItRecord(tester);
      expect(sent, hasLength(2));
      expect(api.boardGets, 2);
    });

    testWidgets('no board on the device after a lesson: the next one waits for the API\'s', (tester) async {
      final hanging = Completer<void>();
      LessonService.send = (_) => hanging.future;
      final service = FakeCourseService(
        boards: {
          'en-it': courseBoard([courseStep(21), courseStep(12, inDeck: true, bin: 2, due: true)]),
        },
        cards: {21: ruleFirstCard(id: 21), 12: questionFirstCard()},
      );
      await pumpScreen(tester, service);
      await tapAndSettle(tester, _learnStart);
      await tapAndSettle(tester, find.text('Next'));
      await tapAndSettle(tester, find.byTooltip('Dismiss lesson'));
      await tester.tap(find.text('Save Progress'));
      await pumpFrames(tester);
      await tester.tap(_reviewMini);
      await pumpFrames(tester);
      expect(find.byType(ExerciseCarouselWidget), findsNothing);
      hanging.complete();
      await letItRecord(tester);
      expect(service.boardCalls, hasLength(2));
      expect(find.byType(ExerciseCarouselWidget), findsOneWidget);
    });
  });
}
