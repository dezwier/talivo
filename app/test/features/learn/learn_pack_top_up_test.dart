import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_pack_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';

import '../../support/mock_api.dart';
import 'lesson_pack_fakes.dart';

User _user({int id = 7, String learning = 'fr'}) => User(
      id: id,
      username: 'tester',
      email: 'tester@example.com',
      langNative: 'en',
      langLearning: learning,
      createdAt: '2026-01-01T00:00:00Z',
    );

/// The lesson API's answer: eight cards, and one exercise for each card of a lesson.
Map<String, dynamic> answerFor(String path, Map<String, dynamic> body) => switch (path) {
      '/lessons/generate' => {
          'concepts': [for (var id = 1; id <= 8; id++) <String, dynamic>{'id': id}],
          'native_language': 'en',
          'due_cards_count': 0,
        },
      '/lessons/generate-exercises' => {
          'exercises': [
            for (final concept in body['concepts'] as List<Map<String, dynamic>>)
              <String, dynamic>{'id': 'made-${concept['id']}', 'type': 'discovery', 'concept': concept},
          ],
        },
      _ => throw StateError('Unexpected path $path'),
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  MockApi(); // the card count the hub asks for
  const volumeChannel = MethodChannel('com.kurenai7968.volume_controller.method');
  final originalPost = LearnService.post;
  final originalSend = LessonService.send;
  late AuthProvider auth;
  late LessonCompletionNotifier completions;
  late LearnController controller;

  /// Every request of a test, oldest first. A `fail()` in `LearnService.post` would not do: a
  /// failed fetch is no error to the app.
  late List<String> requests;
  List<String> generates() => [for (final path in requests) if (path == '/lessons/generate') path];

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(volumeChannel, (_) async => 1.0);
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugReset();
    requests = [];
    LearnService.post = (path, body) async {
      requests.add(path);
      return answerFor(path, body);
    };
    LessonService.send = (_) async {};
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    completions = LessonCompletionNotifier();
    addTearDown(completions.dispose);
    controller = LearnController(auth, kind: CardKind.words);
    controller.filtersReady = true;
    addTearDown(controller.dispose);
    await pumpEventQueue(); // it sends the lessons saved earlier: none
  });

  tearDown(() {
    LearnService.post = originalPost;
    LessonService.send = originalSend;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(volumeChannel, null);
  });

  Future<LessonPack?> readPack(String cardMode) =>
      LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: cardMode, native: 'en', learning: 'fr');

  test('nothing is fetched while a lesson waits in the outbox', () async {
    var tries = 0;
    LessonService.send = (_) async {
      tries++;
      throw NetworkException('offline');
    };
    await LessonOutboxStore.put(pendingLesson(userId: 7));
    await controller.topUpPacks(force: true);
    expect(tries, greaterThan(0));
    expect(requests, isEmpty);
  });

  for (final (age, fetches) in const [(Duration(hours: 1), 0), (Duration(hours: 25), 1)]) {
    test('a lesson of ${age.inHours} hours ago that the API keeps failing on: $fetches packs fetched', () async {
      LessonService.send = (_) async => throw HttpException('server error', 500);
      await LessonOutboxStore.put(pendingLesson(userId: 7, age: age));
      await controller.topUpPacks(cardModes: const ['new']);
      expect(generates(), hasLength(fetches));
      expect(await LessonOutboxStore.pending(), hasLength(1));
    });
  }

  test('a lesson the API fails on since yesterday holds back no newer ones, nor the packs', () async {
    LessonService.send = (lesson) async {
      if (lesson.id == 'stuck') throw ServerException('broken', 500);
    };
    await LessonOutboxStore.put(pendingLesson(userId: 7, id: 'stuck', age: const Duration(hours: 25)));
    await LessonOutboxStore.put(pendingLesson(userId: 7, id: 'second'));
    await LessonOutboxStore.put(pendingLesson(userId: 7, id: 'third'));
    await controller.topUpPacks(cardModes: const ['new']);
    expect([for (final lesson in await LessonOutboxStore.pending()) lesson.id], ['stuck']);
    expect(generates(), hasLength(1));
  });

  test("another user's waiting lesson holds nothing up", () async {
    await LessonOutboxStore.put(pendingLesson(userId: 8));
    await controller.topUpPacks(cardModes: const ['new']);
    expect(generates(), hasLength(1));
  });

  test('the outbox is sent first, then the packs are fetched', () async {
    LessonService.send = (_) async => requests.add('send');
    await LessonOutboxStore.put(pendingLesson(userId: 7));
    await controller.topUpPacks(cardModes: const ['new'], force: true);
    expect(requests.take(2), ['send', '/lessons/generate']);
  });

  test('a pack that is fresh and has a lesson is left alone', () async {
    controller.debugSeedPackForTest(
        packOf('new', lessons: 2, scope: controller.debugScope, fetchedAt: DateTime.now()));
    await controller.topUpPacks(cardModes: const ['new']);
    expect(requests, isEmpty);
  });

  test('a failed fetch keeps the old pack', () async {
    controller.debugSeedPackForTest(packOf('new', lessons: 1, scope: 'other'));
    LearnService.post = (path, body) async => throw NetworkException('offline');
    await controller.topUpPacks(cardModes: const ['new']);
    expect(await readPack('new'), isNotNull);
  });

  test('two moments at once fetch once', () async {
    await Future.wait([
      controller.topUpPacks(cardModes: const ['new'], force: true),
      controller.topUpPacks(cardModes: const ['new'], force: true),
    ]);
    expect(generates(), hasLength(1));
  });

  /// Lets no `/lessons/generate` answer before the returned completer completes.
  Completer<void> holdRequests() {
    final gate = Completer<void>();
    final answer = LearnService.post;
    LearnService.post = (path, body) async {
      final answered = await answer(path, body);
      await gate.future;
      return answered;
    };
    return gate;
  }

  test('a lesson put in the outbox during one fetch holds up the next', () async {
    final gate = holdRequests();
    final topUp = controller.topUpPacks(cardModes: const ['learned', 'new']);
    await pumpEventQueue();
    expect(generates(), hasLength(1));
    LessonService.send = (_) async => throw NetworkException('offline');
    await LessonOutboxStore.put(pendingLesson(userId: 7));
    gate.complete();
    await topUp;
    expect(generates(), hasLength(1));
    expect(await readPack('new'), isNull);
  });

  test('a start without a pack fetches nothing either while a lesson waits', () async {
    LessonService.send = (_) async => throw NetworkException('offline');
    await LessonOutboxStore.put(pendingLesson(userId: 7));
    expect(await controller.generateWorkout('new'), isFalse);
    expect(requests, isEmpty);
    expect(controller.errorMessage, isNotNull);
  });

  test('the kept review lesson shows although nothing can be fetched', () async {
    controller.debugSeedPackForTest(packOf('learned', scope: controller.debugScope));
    LessonService.send = (_) async => throw NetworkException('offline');
    await LessonOutboxStore.put(pendingLesson(userId: 7));
    await controller.topUpPacks();
    expect(controller.exercises, hasLength(10));
  });

  test('a forced top-up during an unforced one fetches again after it', () async {
    final gate = holdRequests();
    final unforced = controller.topUpPacks(cardModes: const ['new']);
    await pumpEventQueue();
    final forced = controller.topUpPacks(cardModes: const ['new'], force: true);
    await pumpEventQueue();
    expect(generates(), hasLength(1));
    gate.complete();
    await Future.wait([unforced, forced]);
    expect(generates(), hasLength(2));
  });

  test('an unforced top-up during another is content with its pack', () async {
    final gate = holdRequests();
    final first = controller.topUpPacks(cardModes: const ['new']);
    await pumpEventQueue();
    final second = controller.topUpPacks(cardModes: const ['new']);
    await pumpEventQueue();
    gate.complete();
    await Future.wait([first, second]);
    expect(generates(), hasLength(1));
  });

  test('nothing is fetched before the filters are ready, nor for the next language until they are again', () async {
    controller.filtersReady = false;
    await controller.topUpPacks(force: true);
    expect(requests, isEmpty);

    controller.filtersReady = true;
    auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    await controller.topUpPacks(force: true);
    expect(requests, isEmpty);

    controller.filtersReady = true;
    auth.debugSetCurrentUserForTest(_user(id: 8, learning: 'es'));
    await controller.topUpPacks(force: true);
    expect(requests, isEmpty);
  });

  test('a search leaves the kept packs alone, and clearing it offers them again', () async {
    for (final cardMode in ['learned', 'new', 'practice']) {
      controller.debugSeedPackForTest(packOf(cardMode, lessons: 2, scope: controller.debugScope));
    }
    final scope = controller.debugScope;
    controller.setSearchQuery('ca');
    controller.setSearchQuery('cat');
    await Future<void>.delayed(const Duration(milliseconds: 400)); // longer than any typing pause
    expect(requests, isEmpty);
    expect(controller.canStartLessonFromCurrentWorkout('new'), isFalse);

    // Another moment, even a pull, would put the searched cards in their place.
    await controller.topUpPacks(force: true);
    expect(requests, isEmpty);
    for (final cardMode in ['learned', 'new', 'practice']) {
      expect((await readPack(cardMode))!.scope, scope);
    }

    controller.setSearchQuery('');
    await pumpEventQueue();
    expect(await controller.generateWorkout('new'), isTrue);
    expect(controller.exercises, hasLength(4));
    expect(requests, isEmpty);
  });

  test('a lesson started during a search is fetched on its own', () async {
    controller.debugSeedPackForTest(packOf('new', lessons: 2, scope: controller.debugScope));
    controller.setSearchQuery('cat');
    expect(await controller.generateWorkout('new'), isTrue);
    expect(generates(), hasLength(1));
  });

  group('lessons the API took', () {
    /// A lesson waits that the API does not take, and a top-up of [cardModes] finds it there.
    Future<void> holdBack({Iterable<String> cardModes = const ['learned', 'new', 'practice']}) async {
      LessonService.send = (_) async => throw NetworkException('offline');
      await LessonOutboxStore.put(pendingLesson(userId: 7));
      await controller.topUpPacks(cardModes: cardModes);
      expect(requests, isEmpty);
      LessonService.send = (_) async {};
    }

    /// The API has no cards: a pack without a lesson always needs a top-up.
    void noCards() => LearnService.post = (path, body) async {
          requests.add(path);
          return {'concepts': <Map<String, dynamic>>[], 'native_language': 'en', 'due_cards_count': 0};
        };

    test('are followed by no top-up when none was held back, whoever sent them, and told once', () async {
      noCards();
      var told = 0;
      completions.addListener(() => told++);
      await LessonService.record(pendingLesson(userId: 7)); // a lesson of Rules or Symbols
      await pumpEventQueue();
      expect(told, 1);
      await LessonOutboxStore.put(pendingLesson(userId: 7));
      await controller.sendSavedLessons();
      await pumpEventQueue();
      expect(told, 2);
      expect(requests, isEmpty);
    });

    for (final held in const [['learned', 'new', 'practice'], ['learned']]) {
      test('are followed by the top-up of $held held back, for all modes, once', () async {
        noCards();
        await holdBack(cardModes: held);
        expect(await LessonService.mayFetch(7), isTrue); // as the board of Rules or Symbols asks
        await pumpEventQueue();
        expect(generates(), hasLength(3));

        await LessonService.record(pendingLesson(userId: 7, id: 'next'));
        await pumpEventQueue();
        expect(generates(), hasLength(3));
      });
    }

    test('are followed by all modes, each once, when a top-up of one mode sent them', () async {
      noCards();
      await holdBack();
      await controller.topUpPacks(cardModes: const ['learned']);
      await pumpEventQueue();
      expect(generates(), hasLength(3));

      await LessonService.record(pendingLesson(userId: 7, id: 'next'));
      await pumpEventQueue();
      expect(generates(), hasLength(3));
    });

    test('a lesson start held back counts as well', () async {
      LessonService.send = (_) async => throw NetworkException('offline');
      await LessonOutboxStore.put(pendingLesson(userId: 7));
      expect(await controller.generateWorkout('new'), isFalse);
      LessonService.send = (_) async {};
      await controller.sendSavedLessons();
      await pumpEventQueue();
      expect(generates(), hasLength(3));
    });

    test('a top-up that went through meanwhile leaves nothing held back', () async {
      noCards();
      await holdBack();
      await LessonOutboxStore.remove('lesson-7');
      await controller.topUpPacks();
      expect(generates(), hasLength(3));
      await LessonService.record(pendingLesson(userId: 7, id: 'next'));
      await pumpEventQueue();
      expect(generates(), hasLength(3));
    });

    test('are followed by nothing before the filters are ready, nor for another user', () async {
      await holdBack();
      controller.filtersReady = false;
      await LessonService.mayFetch(7);
      await pumpEventQueue();
      expect(requests, isEmpty);

      controller.filtersReady = true;
      await holdBack();
      auth.debugSetCurrentUserForTest(_user(id: 8));
      controller.filtersReady = true;
      await LessonService.record(pendingLesson(userId: 8));
      await pumpEventQueue();
      expect(requests, isEmpty);
    });
  });

  test('a lesson sent by a top-up is told like any other', () async {
    var told = 0;
    completions.addListener(() => told++);
    await LessonOutboxStore.put(pendingLesson(userId: 7));
    await controller.topUpPacks(cardModes: const ['new']);
    expect(told, 1);
  });

  group('after the cards changed', () {
    setUp(() {
      for (final cardMode in ['learned', 'new', 'practice']) {
        controller.debugSeedPackForTest(packOf(cardMode, scope: controller.debugScope));
      }
    });

    test('all three packs are fetched again, once', () async {
      await controller.markCardsChanged();
      expect(requests, isEmpty);
      await controller.topUpPacks();
      expect(generates(), hasLength(3));
      await controller.topUpPacks();
      expect(generates(), hasLength(3));
    });

    test('their lessons start meanwhile, and a restart does not forget', () async {
      await controller.markCardsChanged();
      expect(controller.canStartLessonFromCurrentWorkout('new'), isTrue);
      expect((await readPack('new'))!.needsTopUp(scope: controller.debugScope, now: DateTime.now()), isTrue);
    });

    test('a pack that is out of date already is not written again', () async {
      await controller.markCardsChanged();
      expect((await readPack('new'))!.partial, isTrue);
      await ApiResponseCache.instance.clearAll();
      await controller.markCardsChanged();
      expect(await readPack('new'), isNull);
    });

    test('a fetch that ran already does not count: it may not have the change', () async {
      final gate = holdRequests();
      final running = controller.topUpPacks(cardModes: const ['new'], force: true);
      await pumpEventQueue();
      await controller.markCardsChanged();
      final after = controller.topUpPacks(cardModes: const ['new']);
      await pumpEventQueue();
      expect(generates(), hasLength(1));
      gate.complete();
      await Future.wait([running, after]);
      expect(generates(), hasLength(2));
      expect((await readPack('new'))!.partial, isFalse);
    });
  });
}
