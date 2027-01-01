import 'dart:async';
import 'dart:typed_data';

import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/data/example_audio_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_preview.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_example_audio_button.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/shared/data/clip_store.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:audioplayers/audioplayers.dart' show BytesSource;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/pump_app.dart';
import 'course_fakes.dart';
import 'theory_card_fixtures.dart';

class _Transport implements CourseTransport {
  final posts = <String>[];
  Object? reply = {'url': '/assets/audio/examples/it/abc.mp3?v=1'};
  Object? error;

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    posts.add(path);
    if (error != null) throw error!;
    return reply;
  }
}

/// A transport whose POST answers when [reply] completes.
class _HeldTransport implements CourseTransport {
  _HeldTransport(this.reply);

  final Future<Object?> reply;
  final posts = <String>[];

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();

  @override
  Future<dynamic> post(String path, {Object? body}) {
    posts.add(path);
    return reply;
  }
}

/// An [ExampleAudioService] that records what it is asked to play; [hold] keeps a play waiting.
class _FakeExampleAudio implements ExampleAudioService {
  final played = <(int, int)>[];
  Completer<void>? hold;
  Object? error;

  @override
  Future<String> url({required int cardId, required int index, String text = ''}) async => '/x.mp3';

  @override
  Future<void> play({required int cardId, required int index, String text = ''}) async {
    played.add((cardId, index));
    if (hold != null) await hold!.future;
    if (error != null) throw error!;
  }
}

/// The app's languages with TTS for [tts] only (its /languages fetch fails harmlessly in tests).
class _Languages extends LanguagesProvider {
  _Languages(this.tts);

  final Set<String> tts;

  @override
  bool hasTts(String languageCode) => tts.contains(languageCode.trim().toLowerCase());
}

TheoryCard _card({bool audio = false, int examples = 2}) {
  final json = ruleFirstJson(
    question: false,
    examples: [
      for (var i = 0; i < examples; i++) {'text': 'Lo zaino $i è pesante.', 'translation': 'The backpack $i is heavy.'},
    ],
  );
  (json['content'] as Map<String, dynamic>)['audio'] = audio;
  return TheoryCard.fromJson(json);
}

void main() {
  setUp(mockAudioPlayerChannels);
  group('ExampleAudioService', () {
    late _Transport transport;
    late List<String> played;
    late String? keptAs;
    late ExampleAudioService service;

    setUp(() {
      transport = _Transport();
      played = [];
      service = ExampleAudioService(transport: transport, player: (resolve, {keepAs}) async {
        played.add(await resolve());
        keptAs = keepAs;
      });
    });

    test('asks the card\'s example once, then plays from memory', () async {
      expect(await service.url(cardId: 11, index: 1), '/assets/audio/examples/it/abc.mp3?v=1');
      expect(await service.url(cardId: 11, index: 1), '/assets/audio/examples/it/abc.mp3?v=1');
      expect(transport.posts, ['/course/cards/11/examples/1/audio']);
      await service.play(cardId: 11, index: 0);
      expect(transport.posts, ['/course/cards/11/examples/1/audio', '/course/cards/11/examples/0/audio']);
      expect(played, [ApiConfig.absoluteUrl('/assets/audio/examples/it/abc.mp3?v=1')]);
    });

    test('a played clip is kept for its card, example and text', () async {
      await service.play(cardId: 11, index: 2, text: 'la nonna');
      expect(keptAs, ClipStore.nameOf('example', '11|2|la nonna'));
    });

    test('a kept clip plays at once on a network that hangs, and asks nothing', () async {
      final played = <List<int>>[];
      LemmaAudioService.debugPlaySource = (source) async => played.add((source as BytesSource).bytes);
      addTearDown(() => LemmaAudioService.debugPlaySource = null);
      await ClipStore.write(ClipStore.nameOf('example', '11|0|la nonna'), Uint8List.fromList([5]), url: 'https://x/1');
      final hanging = _HeldTransport(Completer<Object?>().future);
      await ExampleAudioService(transport: hanging)
          .play(cardId: 11, index: 0, text: 'la nonna')
          .timeout(const Duration(seconds: 2));
      expect(played, [[5]]);
      expect(hanging.posts, isEmpty);
    });

    test('the same example with another text (the card made again in place) is asked again', () async {
      await service.url(cardId: 11, index: 0, text: 'la nonna');
      await service.url(cardId: 11, index: 0, text: 'la nonna');
      await service.url(cardId: 11, index: 0, text: 'il nonno');
      expect(transport.posts.length, 2);
    });

    test('on the vocab player: a stop while the first ask is made (the learner moved on) plays nothing',
        () async {
      final played = <String>[];
      LemmaAudioService.debugPlayUrl = (url) async => played.add(url);
      addTearDown(() => LemmaAudioService.debugPlayUrl = null);
      final held = Completer<Object?>();
      final slow = _HeldTransport(held.future);
      final real = ExampleAudioService(transport: slow);
      final playing = real.play(cardId: 11, index: 0);
      await Future<void>.delayed(Duration.zero);
      expect(slow.posts, ['/course/cards/11/examples/0/audio']);
      await LemmaAudioService.stop();
      held.complete({'url': 'https://media.example/late.mp3'});
      await playing;
      expect(played, isEmpty);
      await real.play(cardId: 11, index: 0); // the URL is kept: a later tap plays it
      expect(played, ['https://media.example/late.mp3']);
    });

    test('a failed ask is not remembered', () async {
      transport.error = StateError('offline');
      await expectLater(service.url(cardId: 11, index: 0), throwsStateError);
      transport.error = null;
      expect(await service.url(cardId: 11, index: 0), isNotEmpty);
      expect(transport.posts.length, 2);
    });

    test('a reply without a url is an error', () async {
      transport.reply = {'detail': 'nope'};
      await expectLater(service.url(cardId: 11, index: 0), throwsA(isA<FormatException>()));
    });
  });

  group('the speaker on the back', () {
    late _FakeExampleAudio audio;
    late ExampleAudioService previous;

    setUp(() {
      audio = _FakeExampleAudio();
      previous = ExampleAudioService.instance;
      ExampleAudioService.instance = audio;
    });
    tearDown(() => ExampleAudioService.instance = previous);

    Future<void> showBack(WidgetTester tester, TheoryCard card, {String? language = 'it'}) async {
      await pumpLocalizedApp(
        tester,
        Align(alignment: Alignment.topCenter, child: TheoryFlipCard(card: card, learningLanguage: language)),
        size: const Size(390, 844),
        providers: [ChangeNotifierProvider<LanguagesProvider>(create: (_) => _Languages({'it'}))],
      );
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.byKey(const ValueKey<String>(TheoryFlipCard.cardKey)));
      await tester.tapAt(rect.topRight + const Offset(-12, 8));
      await tester.pumpAndSettle();
    }

    bool backVisible(WidgetTester tester) =>
        !tester.widget<Offstage>(find.byKey(const ValueKey<String>(TheoryFlipCard.backKey))).offstage;

    testWidgets('one per example when the language has TTS, also on a card that is not about sounds; '
        'a tap plays that example, the card stays', (tester) async {
      await showBack(tester, _card(audio: false));
      expect(find.byType(TheoryExampleAudioButton), findsNWidgets(2));
      await tester.tap(find.byKey(TheoryExampleAudioButton.keyFor(1)));
      await tester.pumpAndSettle();
      expect(audio.played, [(11, 1)]);
      expect(backVisible(tester), isTrue, reason: 'the tap plays, it does not turn the card');
      await tester.tap(find.byKey(TheoryExampleAudioButton.keyFor(0)));
      await tester.pumpAndSettle();
      expect(audio.played, [(11, 1), (11, 0)]);
    });

    testWidgets('none when the learning language has no TTS, even on a sounds card', (tester) async {
      await showBack(tester, _card(audio: true), language: 'qy');
      expect(find.text('The backpack 0 is heavy.'), findsOneWidget);
      expect(find.byType(TheoryExampleAudioButton), findsNothing);
    });

    testWidgets('none when the card is shown without its learning language', (tester) async {
      await showBack(tester, _card(audio: true), language: null);
      expect(find.text('The backpack 0 is heavy.'), findsOneWidget);
      expect(find.byType(TheoryExampleAudioButton), findsNothing);
    });

    testWidgets('dimmed while it loads, a second tap neither plays nor turns the card; a failure is quiet',
        (tester) async {
      audio.hold = Completer<void>();
      audio.error = StateError('no tts');
      await showBack(tester, _card());
      double alpha() => tester
          .widget<Icon>(find.descendant(of: find.byKey(TheoryExampleAudioButton.keyFor(0)), matching: find.byType(Icon)))
          .color!
          .a;
      final idle = alpha();
      await tester.tap(find.byKey(TheoryExampleAudioButton.keyFor(0)));
      await tester.pump();
      expect(alpha(), lessThan(idle));
      await tester.tap(find.byKey(TheoryExampleAudioButton.keyFor(0)));
      await tester.pumpAndSettle();
      expect(audio.played, [(11, 0)]);
      expect(backVisible(tester), isTrue);
      audio.hold!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsNothing);
      expect(alpha(), idle);
    });
  });

  testWidgets('closing the card preview stops an example still being made', (tester) async {
    final played = <String>[];
    LemmaAudioService.debugPlayUrl = (url) async => played.add(url);
    addTearDown(() => LemmaAudioService.debugPlayUrl = null);
    final ask = Completer<String>();
    final playing = LemmaAudioService.playResolved(() => ask.future);
    await pumpLocalizedApp(
      tester,
      TheoryCardPreview(step: courseStep(1), service: FakeCourseService(cards: {1: _card()})),
    );
    await tester.pumpWidget(const SizedBox()); // the page closes
    ask.complete('https://media.example/late.mp3');
    await playing;
    for (var n = 0; n < 3; n++) {
      await tester.pump(const Duration(milliseconds: 1)); // the player's stop
    }
    expect(played, isEmpty);
  });
}
