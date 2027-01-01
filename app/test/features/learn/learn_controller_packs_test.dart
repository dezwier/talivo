import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/shared/data/clip_store.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_pack_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

import '../../core/images/fake_image_disk_cache.dart';
import '../../support/mock_api.dart';
import '../course/course_fakes.dart' show mockAudioPlayerChannels;
import 'lesson_pack_fakes.dart';

User _user({int id = 7, String learning = 'fr'}) => User(
      id: id,
      username: 'tester',
      email: 'tester@example.com',
      langNative: 'en',
      langLearning: learning,
      createdAt: '2026-01-01T00:00:00Z',
    );

void main() {
  final mockApi = MockApi(); // the card count the hub asks for
  const volumeChannel = MethodChannel('com.kurenai7968.volume_controller.method');
  final originalPost = LearnService.post;
  final originalSend = LessonService.send;
  late AuthProvider auth;
  late LearnController controller;

  LearnController newController() {
    final made = LearnController(auth, kind: CardKind.words);
    made.filtersReady = true;
    addTearDown(made.dispose);
    return made;
  }

  void setVolume(double volume) => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(volumeChannel, (_) async => volume);

  setUp(() {
    mockAudioPlayerChannels(); // a lesson's end stops its audio
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugReset();
    setVolume(1);
    LearnService.post = (path, body) => fail('no request expected: $path');
    LessonService.send = (_) async {};
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    controller = newController();
  });

  tearDown(() {
    LearnService.post = originalPost;
    LessonService.send = originalSend;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(volumeChannel, null);
  });

  void seed(String cardMode, {int lessons = 2, int? cardsEach, int due = 0, String? scope, DateTime? fetchedAt}) =>
      controller.debugSeedPackForTest(packOf(
        cardMode,
        lessons: lessons,
        cardsEach: cardsEach,
        due: due,
        scope: scope ?? controller.debugScope,
        fetchedAt: fetchedAt,
      ));

  bool canStart(LearnController learn, String cardMode) => learn.canStartLessonFromCurrentWorkout(cardMode);

  Future<bool> generate(String cardMode) => controller.generateWorkout(cardMode);

  Future<LessonPack?> readPack(String cardMode, {int userId = 7, String learning = 'fr'}) => LessonPackStore.read(
        userId: userId,
        kind: CardKind.words,
        cardMode: cardMode,
        native: 'en',
        learning: learning,
      );

  /// Answers the exercise on screen; the made-up ones have no lemma, which an answer needs.
  void answerOne(LearnController learn) {
    final shown = learn.exercises[learn.currentLessonIndex];
    learn.completeExerciseTracking(
      shown.copyWith(type: ExerciseType.swipeExercise, concept: {
        ...shown.concept,
        'learning_lemma': {'id': 51, 'script_id': 1, 'translation': 'chat', 'language_code': 'fr'},
      }),
      ExerciseOutcome.succeeded,
    );
  }

  void startAndAnswerOne(LearnController learn, {required String cardMode}) {
    expect(canStart(learn, cardMode), isTrue);
    expect(learn.startLesson(), isTrue);
    answerOne(learn);
  }

  Future<void> switchLearningLanguage(String code) async {
    auth.debugSetCurrentUserForTest(_user(learning: code));
    await controller.loadPacks();
  }

  /// Puts an API of [concepts] cards behind the app that answers nothing before the returned
  /// completer completes; the requests so far are in the returned list.
  (Completer<void>, List<String>) slowApi({required int concepts}) {
    requestFor(fakeApi(concepts: concepts));
    final answer = LearnService.post;
    final gate = Completer<void>();
    final paths = <String>[];
    LearnService.post = (path, body) async {
      paths.add(path);
      await gate.future;
      return answer(path, body);
    };
    return (gate, paths);
  }

  group('starting a lesson', () {
    test('a lesson starts from the pack without a request', () {
      seed('learned', cardsEach: 10);
      expect(canStart(controller, 'learned'), isTrue);
      expect(controller.startLesson(), isTrue);
      expect(controller.exercises.length, 10);
    });

    test('a day-old pack still starts without a request', () async {
      seed('learned', fetchedAt: DateTime.now().subtract(const Duration(days: 3)));
      expect(await generate('learned'), isTrue);
      expect(controller.startLesson(), isTrue);
    });

    test('a pack of other filters is not offered', () {
      seed('new', scope: 'other');
      expect(canStart(controller, 'new'), isFalse);
    });

    test('a filter change takes the pack off, and back again', () {
      seed('learned');
      final before = controller.selectedTopicIds;
      controller.batchUpdateFilters(topicIds: {42});
      expect(controller.exercises, isEmpty);
      expect(canStart(controller, 'learned'), isFalse);
      controller.batchUpdateFilters(topicIds: before);
      expect(canStart(controller, 'learned'), isTrue);
    });

    test('the word types are part of the filters', () {
      final before = controller.debugScope;
      controller.batchUpdateFilters(wordTypes: {'noun'});
      expect(controller.debugScope, isNot(before));
    });

    test('a pack without a lesson starts nothing', () {
      seed('learned', lessons: 0);
      expect(canStart(controller, 'learned'), isFalse);
      expect(controller.startLesson(), isFalse);
      expect(controller.isLessonActive, isFalse);
    });

    test('without a pack, two requests for one lesson and then the lesson', () async {
      final api = fakeApi(concepts: 4);
      requestFor(api);
      expect(await generate('new'), isTrue);
      expect(api.generate.single['card_mode'], 'new');
      expect(api.generate.single['max_n'], 4);
      expect(api.generateExercises, hasLength(1));
      expect(api.generate.single['include_without_user_lemma'], isTrue);
      expect(api.generate.single['include_with_user_lemma'], isFalse);
      expect(controller.exercises.length, 4);
      expect(controller.cardMode, 'new');
      expect(controller.isRefreshing, isFalse);
      expect(controller.startLesson(), isTrue);
      expect((await readPack('new'))!.lessons.length, 1);
    });

    test('a start does not wait for a running top-up of the whole pack', () async {
      final (gate, paths) = slowApi(concepts: 10);
      final topUp = controller.topUpPacks(cardModes: const ['learned']);
      await pumpEventQueue();
      expect(paths, hasLength(1));

      final api = fakeApi(concepts: 10);
      requestFor(api);
      expect(await generate('learned'), isTrue);
      expect(api.generate.single['max_n'], 10);
      expect(controller.startLesson(), isTrue);
      final shown = controller.exercises;
      gate.complete();
      await topUp;
      expect(controller.exercises, same(shown));
    });

    test('the next top-up fills the practice pool of a start without a pack', () async {
      requestFor(fakeApi(concepts: 20));
      expect(await generate('practice'), isTrue);
      expect((await readPack('practice'))!.lessons.length, 1);

      final api = fakeApi(concepts: 100);
      requestFor(api);
      await controller.topUpPacks(cardModes: const ['practice']);
      expect(api.generate.single['max_n'], 100);
      expect((await readPack('practice'))!.lessons.length, 5);
      await controller.topUpPacks(cardModes: const ['practice']);
      expect(api.generate, hasLength(1));
    });

    test('a failed top-up says so and starts nothing', () async {
      requestFor(fakeApi(failGenerate: true));
      expect(await generate('new'), isFalse);
      expect(controller.errorMessage, isNotNull);
      expect(controller.isRefreshing, isFalse);
    });

    test('nothing due is not an error', () async {
      requestFor(fakeApi());
      expect(await generate('learned'), isFalse);
      expect(controller.errorMessage, isNull);
    });

    test('without a user the language error shows', () async {
      auth.debugSetCurrentUserForTest(null);
      expect(await generate('learned'), isFalse);
      expect(controller.errorMessage, contains('learning language'));
    });

    test('signing out while a start gets ready starts nothing', () async {
      final starting = generate('learned');
      auth.debugSetCurrentUserForTest(null);
      expect(await starting, isFalse);
    });

    test('listening exercises are left out when the device is silent at the start', () async {
      final pack = packOf('learned', cardsEach: 3, scope: controller.debugScope);
      pack.lessons.first.exercises.first['type'] = 'match_audio_image';
      controller.debugSeedPackForTest(pack);

      setVolume(0);
      expect(await generate('learned'), isTrue);
      expect(controller.exercises.length, 2);

      setVolume(1);
      expect(await generate('learned'), isTrue);
      expect(controller.exercises.length, 3);
    });

    test('an exercise that cannot be read makes the pack no pack', () async {
      final pack = packOf('learned', scope: controller.debugScope);
      pack.lessons.first.exercises.first.remove('concept');
      controller.debugSeedPackForTest(pack);
      final restarted = newController();
      await restarted.initialize();
      await pumpEventQueue(); // the card count
      expect(restarted.exercises, isEmpty);
      expect(canStart(restarted, 'learned'), isFalse);

      // It is fetched again although it is fresh.
      final api = fakeApi(concepts: 10);
      requestFor(api);
      await restarted.topUpPacks(cardModes: const ['learned']);
      expect(api.generate, hasLength(1));
      expect(canStart(restarted, 'learned'), isTrue);
    });
  });

  group("a pack's audio and images", () {
    late FakeImageDiskCache disk;

    setUp(() {
      mockApi.reset();
      disk = FakeImageDiskCache();
      ConceptImageCache.debugUseDiskCache(disk);
    });
    tearDown(() => ConceptImageCache.debugUseDiskCache(null));

    List<String> clipRequests() => [
          for (final request in mockApi.requests)
            if (request.url.path.endsWith('.mp3')) request.url.pathSegments.last,
        ];

    test('are fetched when a pack is kept', () async {
      requestFor(fakeApi(concepts: 3, mediaFrom: 900));
      await controller.topUpPacks(cardModes: const ['new']);
      await pumpEventQueue();
      expect(clipRequests(), containsAll(['901.mp3', '902.mp3', '903.mp3']));
      expect(disk.downloads, [for (var id = 1; id <= 3; id++) 'https://media.talivo.org/assets/$id.webp']);
    });

    test('are not fetched ahead for a lesson under a search', () async {
      controller.setSearchQuery('cat');
      await pumpEventQueue();
      requestFor(fakeApi(concepts: 3, mediaFrom: 950));
      expect(await generate('new'), isTrue);
      await pumpEventQueue();
      expect(clipRequests(), isEmpty);
      expect(disk.downloads, isEmpty);
      expect(await ClipStore.read(ClipStore.nameOf('lemma', '951')), isNull);
    });
  });

  group('using a lesson up', () {
    test('a review lesson leaves the pack at its first answer, and stays gone after a restart', () async {
      seed('learned', cardsEach: 10);
      startAndAnswerOne(controller, cardMode: 'learned');
      final usedLesson = controller.exercises.first.id;
      answerOne(controller); // a second answer takes no second lesson
      expect((await readPack('learned'))!.lessons.length, 1);

      final restarted = newController();
      await restarted.loadPacks();
      expect(canStart(restarted, 'learned'), isTrue);
      expect(restarted.exercises.first.id, isNot(usedLesson));
    });

    test('a lesson left without an answer is still there', () async {
      seed('new', cardsEach: 4);
      expect(canStart(controller, 'new'), isTrue);
      controller.startLesson();
      await controller.dismissLesson();
      expect((await readPack('new'))!.lessons.length, 2);
      expect(canStart(controller, 'new'), isTrue);
    });

    test('practice starts again and again', () async {
      seed('practice', lessons: 5, cardsEach: 20);
      for (var i = 0; i < 3; i++) {
        startAndAnswerOne(controller, cardMode: 'practice');
        expect(controller.exercises.length, 20);
        await controller.finishLesson();
        controller.dismissReportCard();
      }
      expect((await readPack('practice'))!.lessons.length, 5);
    });

    test("the due count is the fetch's minus the cards used", () {
      seed('learned', cardsEach: 10, due: 34);
      startAndAnswerOne(controller, cardMode: 'learned');
      expect(controller.keptDueCards, 24);
    });

    test('a card learned in a lesson of its own leaves the New pack at its first answer', () async {
      seed('new');
      requestFor(fakeApi(concepts: 1));
      expect(canStart(controller, 'new'), isTrue);
      expect(await controller.generateSingleConceptLesson(conceptId: 1), isTrue);
      expect(controller.startLesson(), isTrue);
      expect((await readPack('new'))!.lessons.first.concepts, hasLength(4));
      answerOne(controller);
      List<Object?> cardsOf(PackLesson lesson) => [for (final concept in lesson.concepts) concept['id']];
      expect((await readPack('new'))!.lessons.map(cardsOf), [
        [2, 3, 4],
        [5, 6, 7, 8],
      ]);
      await controller.dismissLesson();

      LearnService.post = (path, body) => fail('no request expected: $path');
      expect(await generate('new'), isTrue);
      expect([for (final exercise in controller.exercises) exercise.concept['id']], [2, 3, 4]);
    });
  });

  group('a lesson during a search', () {
    /// Starts a [cardMode] lesson under the search "cat"; the API has [concepts] cards for it.
    Future<FakeApi> startSearched(String cardMode, {required int concepts}) async {
      controller.setSearchQuery('cat');
      final api = fakeApi(concepts: concepts);
      requestFor(api);
      expect(await generate(cardMode), isTrue);
      expect(api.generate, hasLength(1));
      expect(controller.startLesson(), isTrue);
      return api;
    }

    List<List<Object?>> cardsOf(LessonPack pack) => [
          for (final lesson in pack.lessons) [for (final concept in lesson.concepts) concept['id']],
        ];

    /// Answers one exercise, ends the lesson and clears the search; no request from then on.
    Future<void> answerOneAndClear() async {
      answerOne(controller);
      await controller.finishLesson();
      controller.dismissReportCard();
      await controller.waitForDbUpdate();
      LearnService.post = (path, body) => fail('no request expected: $path');
      controller.setSearchQuery('');
    }

    for (final cardMode in const ['learned', 'new']) {
      test('takes only the answered card out of the kept $cardMode pack', () async {
        seed(cardMode, lessons: 3, due: 40);
        final before = cardsOf((await readPack(cardMode))!);
        await startSearched(cardMode, concepts: 3); // cards 1, 2 and 3, also in the kept pack
        expect(cardsOf((await readPack(cardMode))!), before);
        await answerOneAndClear();

        final kept = (await readPack(cardMode))!;
        expect(cardsOf(kept), [before.first.sublist(1), ...before.skip(1)]);
        expect(kept.dueCardsLeft, cardMode == 'learned' ? 39 : 40);
        expect(await generate(cardMode), isTrue);
        expect([for (final exercise in controller.exercises) exercise.concept['id']], before.first.sublist(1));
      });
    }

    test('takes a card out once, and not for an exercise that is no answer', () async {
      seed('learned', due: 40);
      await startSearched('learned', concepts: 3);
      answerOne(controller);
      answerOne(controller); // the same card again
      controller.nextCard();
      controller.completeExerciseTracking(
          controller.exercises[controller.currentLessonIndex], ExerciseOutcome.succeeded); // card 2's discovery
      final kept = (await readPack('learned'))!;
      expect(cardsOf(kept).first, [2, 3, 4, 5, 6, 7, 8, 9, 10]);
      expect(kept.dueCardsLeft, 39);
    });

    test('leaves the kept practice pool as it was', () async {
      seed('practice', lessons: 5);
      final kept = (await readPack('practice'))!.toJson();
      await startSearched('practice', concepts: 3);
      await answerOneAndClear();
      expect((await readPack('practice'))!.toJson(), kept);
      expect(cardsOf((await readPack('practice'))!).expand((cards) => cards), hasLength(100));
      expect(await generate('practice'), isTrue);
      expect(controller.exercises, hasLength(20));
    });

    test('is not kept on the device', () async {
      await startSearched('practice', concepts: 3);
      expect(await readPack('practice'), isNull);
    });

    test('is offered again when left without an answer, and not once it was answered', () async {
      final api = await startSearched('new', concepts: 3);
      await controller.dismissLesson();
      expect(await generate('new'), isTrue);
      expect(api.generate, hasLength(1));

      expect(controller.startLesson(), isTrue);
      answerOne(controller);
      await controller.finishLesson();
      controller.dismissReportCard();
      expect(await generate('new'), isTrue);
      expect(api.generate, hasLength(2));
    });

    test('is gone with its search text', () async {
      await startSearched('new', concepts: 3);
      await controller.dismissLesson();
      controller.setSearchQuery('dog');
      expect(canStart(controller, 'new'), isFalse);
      controller.setSearchQuery('cat');
      expect(canStart(controller, 'new'), isFalse);
    });
  });

  group('another language or user', () {
    test("switching language keeps the other pair's pack on the device", () async {
      seed('learned');
      await switchLearningLanguage('es');
      expect(await readPack('learned'), isNotNull);
      expect(canStart(controller, 'learned'), isFalse);

      await switchLearningLanguage('fr');
      expect(canStart(controller, 'learned'), isTrue);
    });

    test('another user gets nothing of the first', () async {
      seed('learned');
      auth.debugSetCurrentUserForTest(_user(id: 8));
      await controller.loadPacks();
      expect(canStart(controller, 'learned'), isFalse);
      expect(controller.exercises, isEmpty);
    });

    test('a pack fetched for the language before the switch is dropped', () async {
      final (gate, paths) = slowApi(concepts: 3);
      final topUp = controller.topUpPacks(cardModes: const ['learned']);
      await pumpEventQueue();
      expect(paths, hasLength(1));
      await switchLearningLanguage('es');
      gate.complete();
      await topUp;
      expect(await readPack('learned'), isNull);
      expect(await readPack('learned', learning: 'es'), isNull);
    });
  });

  group('topping up', () {
    test('opening the hub shows the kept review lesson', () async {
      seed('learned', due: 12);
      final restarted = newController();
      await restarted.initialize();
      await pumpEventQueue(); // the card count
      expect(restarted.exercises, hasLength(10));
    });

    test('a fresh pack is left alone unless forced', () async {
      seed('new');
      await controller.topUpPacks(cardModes: const ['new']);
      final api = fakeApi(concepts: 8);
      requestFor(api);
      await controller.topUpPacks(cardModes: const ['new'], force: true);
      expect(api.generate, hasLength(1));
    });

    test('a failed fetch keeps the old pack', () async {
      seed('new', scope: 'other');
      requestFor(fakeApi(failGenerate: true));
      await controller.topUpPacks(cardModes: const ['new']);
      expect((await readPack('new'))!.scope, 'other');
      LearnService.post = (path, body) async => throw NetworkException('offline');
      await controller.topUpPacks(cardModes: const ['new']);
      expect(await readPack('new'), isNotNull);
    });

    for (final (cardMode, lessons, concepts) in const [('practice', 5, 100), ('learned', 3, 50)]) {
      test('a $cardMode fetch cut short leaves a fuller pack, and the next top-up completes it', () async {
        seed(cardMode, lessons: lessons);
        requestFor(fakeApi(concepts: concepts, failExercisesAt: 2));
        await controller.topUpPacks(cardModes: [cardMode], force: true);
        final kept = (await readPack(cardMode))!;
        expect(kept.lessons, hasLength(lessons));
        expect(kept.lessons.first.exercises.first['id'], '$cardMode-1');
        expect(kept.partial, isTrue);

        requestFor(fakeApi(concepts: concepts));
        await controller.topUpPacks(cardModes: [cardMode]);
        final whole = (await readPack(cardMode))!;
        expect(whole.lessons, hasLength(5));
        expect(whole.lessons.first.exercises.first['id'], 'exercise-1');
        expect(whole.partial, isFalse);
      });
    }

    test('a fetch cut short of a stale pack marks that one too', () async {
      seed('practice', lessons: 5, fetchedAt: DateTime.now().subtract(const Duration(hours: 25)));
      requestFor(fakeApi(concepts: 100, failExercisesAt: 2));
      await controller.topUpPacks(cardModes: const ['practice']);
      final kept = (await readPack('practice'))!;
      expect(kept.lessons, hasLength(5));
      expect(kept.partial, isTrue);
    });

    test('a fetch cut short replaces a pack with fewer lessons left, or of other filters', () async {
      for (final (lessons, scope) in [(1, controller.debugScope), (5, 'other')]) {
        seed('practice', lessons: lessons, scope: scope);
        requestFor(fakeApi(concepts: 100, failExercisesAt: 3));
        await controller.topUpPacks(cardModes: const ['practice'], force: true);
        final kept = (await readPack('practice'))!;
        expect(kept.scope, controller.debugScope);
        expect(kept.lessons, hasLength(2));
        expect(kept.partial, isTrue);
      }
    });

    test('a fetch cut short replaces a fuller pack held back by a language switch, whose lessons may start again',
        () async {
      seed('new', lessons: 5);
      await pumpEventQueue();
      await LessonPackStore.holdBack(7, 'en', 'fr');
      final restarted = newController();
      await restarted.loadPacks();
      expect(restarted.isHeldBack('new'), isTrue);
      expect(canStart(restarted, 'new'), isFalse);

      requestFor(fakeApi(concepts: 20, failExercisesAt: 2));
      await restarted.topUpPacks(cardModes: const ['new']);
      expect(restarted.isHeldBack('new'), isFalse);
      expect(canStart(restarted, 'new'), isTrue);
      final kept = (await readPack('new'))!;
      expect(kept.lessons, hasLength(1));
      expect(kept.heldBack, isFalse);
    });

    test('two moments at once fetch once', () async {
      final api = fakeApi(concepts: 4);
      requestFor(api);
      await Future.wait([
        controller.topUpPacks(cardModes: const ['new'], force: true),
        controller.topUpPacks(cardModes: const ['new'], force: true),
      ]);
      expect(api.generate, hasLength(1));
    });

    test('filters changed during a fetch: the packs of the new filters are fetched', () async {
      final (gate, paths) = slowApi(concepts: 4);
      final first = controller.topUpPacks(cardModes: const ['new']);
      await pumpEventQueue();
      controller.batchUpdateFilters(topicIds: {42});
      final second = controller.topUpPacks(cardModes: const ['new']);
      await pumpEventQueue();
      expect(paths, hasLength(2));
      gate.complete();
      await Future.wait([first, second]);
      expect((await readPack('new'))!.scope, controller.debugScope);
      expect(canStart(controller, 'new'), isTrue);
    });

    for (final answered in [false, true]) {
      test('a pack fetched while a lesson was started (answered: $answered) does not bring it back', () async {
        seed('learned');
        final (gate, paths) = slowApi(concepts: 30);
        final topUp = controller.topUpPacks(cardModes: const ['learned'], force: true);
        await pumpEventQueue();
        expect(paths, hasLength(1));
        expect(canStart(controller, 'learned'), isTrue);
        expect(controller.startLesson(), isTrue);
        if (answered) {
          answerOne(controller);
          await controller.finishLesson();
          controller.dismissReportCard();
        }
        gate.complete();
        await topUp;
        expect((await readPack('learned'))!.lessons.length, answered ? 1 : 2);
        expect(controller.isLessonActive, !answered);
      });
    }

    test('nothing replaces a running lesson or its report', () async {
      seed('learned');
      requestFor(fakeApi(concepts: 20));
      expect(canStart(controller, 'learned'), isTrue);
      expect(controller.startLesson(), isTrue);
      final shown = controller.exercises;

      // What a topics refresh or a script clamp does in the background.
      controller.batchUpdateFilters(topicIds: {1, 2, 3});
      for (final report in [false, true]) {
        if (report) await controller.finishLesson();
        expect(await generate('new'), isFalse);
        await controller.topUpPacks(cardModes: const ['learned'], force: true);
        expect(controller.isLessonActive, !report);
        expect(controller.showReportCard, report);
        expect(controller.exercises, same(shown));
        expect(controller.cardMode, 'learned');
      }
    });
  });

  test('without a connection the card total is the one last loaded', () async {
    mockApi.dictionaryItems = [for (var id = 1; id <= 3; id++) {'concept_id': id}];
    await controller.loadAccessibleCardCount();
    expect(controller.accessibleCardCount, 3);

    mockApi.offline = true;
    addTearDown(mockApi.reset);
    final restarted = newController();
    await restarted.loadAccessibleCardCount();
    expect(restarted.accessibleCardCount, 3);
  });

  test('clearDisplayedStateForLanguageSwitch clears the hub', () {
    seed('learned', due: 5);
    expect(canStart(controller, 'learned'), isTrue);
    controller.clearDisplayedStateForLanguageSwitch();
    expect(controller.exercises, isEmpty);
  });
}
