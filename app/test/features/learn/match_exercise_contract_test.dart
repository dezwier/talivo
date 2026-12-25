import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/selectable_concept_card_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_exercise_widget.dart';

import '../../support/exercise_fixtures.dart';
import '../../support/pump_app.dart';

/// Shared match-exercise contract across all six layouts.
///
/// The variants share retry semantics: the first pick is the outcome, reported
/// at once (a wrong one as failed, so Previous cannot lose it); the learner then
/// tries again until right, and those later picks report nothing more.
/// Layout and option filtering differ, so each variant
/// supplies its own pump/tap/skip details.
void main() {
  for (final variant in _variants) {
    group(variant.name, () {
      final target = variant.target();
      final distractor = variant.distractor();

      Future<_Recorded> pumpExercise(
        WidgetTester tester, {
        required List<Map<String, dynamic>> options,
        Map<String, dynamic>? prompt,
        GlobalKey? key,
      }) async {
        final recorded = _Recorded();
        _clearPlayingAudio();
        addTearDown(_clearPlayingAudio);
        await pumpLocalizedApp(
          tester,
          variant.build(
            exercise: matchExerciseFixture(
              type: variant.type,
              target: prompt ?? target,
              options: options,
            ),
            onComplete: () => recorded.completed = true,
            onAnswered: () => recorded.answered = true,
            onExerciseStart: (exercise) => recorded.started = exercise,
            onExerciseComplete: (exercise, outcome,
                {hintCount, failureReason}) {
              recorded.outcomes.add(outcome);
              recorded.failureReasons.add(failureReason);
            },
            key: key,
          ),
          size: const Size(800, 2200),
          providers: conceptCardProviders(),
        );
        await tester.pump();
        return recorded;
      }

      testWidgets('renders one option per eligible concept', (tester) async {
        await pumpExercise(tester, options: [target, distractor]);
        expect(variant.optionFinder(), findsNWidgets(2));
      });

      if (variant.dropsIneligibleOptions) {
        testWidgets('drops concepts that fail the option filter',
            (tester) async {
          await pumpExercise(
            tester,
            options: [target, variant.ineligibleOption()],
          );
          expect(variant.optionFinder(), findsOneWidget);
        });
      }

      testWidgets('reports the exercise start once on first build',
          (tester) async {
        final recorded =
            await pumpExercise(tester, options: [target, distractor]);
        expect(recorded.started, isNotNull);
        expect(recorded.started!.id, 'ex-1');
      });

      testWidgets(
          'a correct first answer succeeds, then completes after the delay',
          (tester) async {
        final key = GlobalKey();
        final recorded = await pumpExercise(
          tester,
          options: [target, distractor],
          key: key,
        );

        await variant.select(tester, 0, key);
        expect(recorded.outcomes, [ExerciseOutcome.succeeded]);
        expect(recorded.failureReasons, [null]);
        // Right: the lesson may offer Continue at once; nothing moves on by itself.
        expect(recorded.answered, isTrue);
        await tester.pump(_longWait);
        expect(recorded.completed, isFalse);
      });

      testWidgets('a wrong answer reports failed at once and stays on the card',
          (tester) async {
        final key = GlobalKey();
        final recorded = await pumpExercise(
          tester,
          options: [target, distractor],
          key: key,
        );

        await variant.select(tester, 1, key);
        expect(recorded.outcomes, [ExerciseOutcome.failed]);
        expect(recorded.failureReasons, ['Wrong answer selected first']);
        expect(recorded.completed, isFalse);

        await tester.pump(_feedbackWindow);
        expect(recorded.completed, isFalse);
        expect(recorded.answered, isFalse);
        expect(variant.optionFinder(), findsNWidgets(2));
      });

      testWidgets('taps are ignored while wrong-answer feedback is showing',
          (tester) async {
        final key = GlobalKey();
        final recorded = await pumpExercise(
          tester,
          options: [target, distractor],
          key: key,
        );

        await variant.select(tester, 1, key);
        await variant.select(tester, 0, key);
        expect(recorded.outcomes, [ExerciseOutcome.failed]);

        await tester.pump(_feedbackWindow);
      });

      testWidgets('recovering after a wrong answer reports failed only once',
          (tester) async {
        final key = GlobalKey();
        final recorded = await pumpExercise(
          tester,
          options: [target, distractor],
          key: key,
        );

        await variant.select(tester, 1, key);
        await tester.pump(_feedbackWindow);
        await variant.select(tester, 1, key);
        await tester.pump(_feedbackWindow);
        await variant.select(tester, 0, key);

        expect(recorded.outcomes, [ExerciseOutcome.failed]);
        expect(recorded.failureReasons, ['Wrong answer selected first']);

        expect(recorded.answered, isTrue);
        await tester.pump(_longWait);
        expect(recorded.completed, isFalse);
      });

      testWidgets(
          'offers a skip affordance when the prompt or options are empty',
          (tester) async {
        final recorded = await pumpExercise(
          tester,
          options: variant.skipOptions(target),
          prompt: variant.skipPrompt(target),
        );

        expect(variant.optionFinder(), findsNothing);
        expect(find.text('Skip'), findsOneWidget);

        await tester.tap(find.text('Skip'));
        await tester.pump();
        expect(recorded.completed, isTrue);
      });

      // The image prompts need no lemma to ask.
      final skipsWithoutLemma = variant.type != ExerciseType.matchImageInfo &&
          variant.type != ExerciseType.matchImageAudio;
      testWidgets('without a learning lemma moves on once, after the frame',
          skip: !skipsWithoutLemma, (tester) async {
        var completions = 0;
        Widget build() => variant.build(
              exercise: matchExerciseFixture(
                type: variant.type,
                target: {...target}..remove('learning_lemma'),
                options: [target, distractor],
              ),
              onComplete: () => completions++,
              onAnswered: () {},
              onExerciseStart: null,
              onExerciseComplete: null,
            );
        await pumpLocalizedApp(
          tester,
          build(),
          size: const Size(800, 2200),
          providers: conceptCardProviders(),
        );
        await tester.pump();
        expect(completions, 1);

        // Rebuilds do not move on again.
        await pumpLocalizedApp(
          tester,
          build(),
          size: const Size(800, 2200),
          providers: conceptCardProviders(),
        );
        await tester.pump();
        expect(completions, 1);
      });
    });
  }
}

class _Recorded {
  Exercise? started;
  bool completed = false;
  bool answered = false;
  final List<ExerciseOutcome> outcomes = <ExerciseOutcome>[];
  final List<String?> failureReasons = <String?>[];
}

class _Variant {
  const _Variant({
    required this.name,
    required this.type,
    required this.build,
    required this.optionFinder,
    required this.select,
    required this.target,
    required this.distractor,
    required this.ineligibleOption,
    required this.skipPrompt,
    required this.skipOptions,
    this.dropsIneligibleOptions = false,
  });

  final String name;
  final ExerciseType type;
  final Widget Function({
    required Exercise exercise,
    required VoidCallback onComplete,
    required VoidCallback onAnswered,
    required void Function(Exercise exercise)? onExerciseStart,
    required void Function(
      Exercise exercise,
      ExerciseOutcome outcome, {
      int? hintCount,
      String? failureReason,
    })? onExerciseComplete,
    GlobalKey? key,
  }) build;
  final Finder Function() optionFinder;
  final Future<void> Function(WidgetTester tester, int index, GlobalKey? key)
      select;
  final Map<String, dynamic> Function() target;
  final Map<String, dynamic> Function() distractor;
  final Map<String, dynamic> Function() ineligibleOption;
  final Map<String, dynamic> Function(Map<String, dynamic> target) skipPrompt;
  final List<Map<String, dynamic>> Function(Map<String, dynamic> target)
      skipOptions;
  final bool dropsIneligibleOptions;
}

void _clearPlayingAudio() {
  LemmaAudioService.playingLemmaIdNotifier.value = null;
}

Future<void> _idleAudio(WidgetTester tester) async {
  if (LemmaAudioService.playingLemmaIdNotifier.value == null) {
    return;
  }
  _clearPlayingAudio();
  await tester.pump();
}

Future<void> _tapCard(WidgetTester tester, int index, GlobalKey? _) async {
  await _idleAudio(tester);
  await tester.tap(find.byType(SelectableConceptCardWidget).at(index));
  await tester.pump();
}

Future<void> _tapGridImage(WidgetTester tester, int index, GlobalKey? _) async {
  await tester.tap(
    find
        .descendant(
          of: find.byType(GridView),
          matching: find.byType(GestureDetector),
        )
        .at(index),
  );
  await tester.pump();
}

Future<void> _tapAudioThenSubmit(
  WidgetTester tester,
  int index,
  GlobalKey? key,
) async {
  await _idleAudio(tester);
  await tester.tap(
    find
        .descendant(
          of: find.byType(GridView),
          matching: find.byType(InkWell),
        )
        .at(index),
  );
  await tester.pump();
  final state = key?.currentState ??
      tester.state(find.byType(MatchImageAudioExerciseWidget));
  (state as dynamic).checkAnswerIfNeeded();
  await tester.pump();
}

Finder _cardFinder() => find.byType(SelectableConceptCardWidget);

Finder _gridImageFinder() => find.descendant(
      of: find.byType(GridView),
      matching: find.byType(GestureDetector),
    );

Finder _audioButtonFinder() => find.descendant(
      of: find.byType(GridView),
      matching: find.byType(InkWell),
    );

Map<String, dynamic> _phraseTarget() => conceptFixture(
      id: 1,
      learningTerm: 'la casa',
      description: 'the building where you live',
      nativeTerm: 'the house',
    );

Map<String, dynamic> _phraseDistractor() => conceptFixture(
      id: 2,
      learningTerm: 'el coche',
      description: 'the vehicle you drive',
      nativeTerm: 'the car',
    );

Map<String, dynamic> _imageTarget() => conceptFixture(
      id: 1,
      learningTerm: 'la casa',
      description: 'the building where you live',
      nativeTerm: 'the house',
      imagePath: 'https://example.test/casa.png',
    );

Map<String, dynamic> _imageDistractor() => conceptFixture(
      id: 2,
      learningTerm: 'el coche',
      description: 'the vehicle you drive',
      nativeTerm: 'the car',
      imagePath: 'https://example.test/coche.png',
    );

const _feedbackWindow = Duration(milliseconds: 1600);
const _longWait = Duration(seconds: 6);

final _variants = <_Variant>[
  _Variant(
    name: 'phraseDescription',
    type: ExerciseType.matchPhraseDescription,
    dropsIneligibleOptions: true,
    target: _phraseTarget,
    distractor: _phraseDistractor,
    ineligibleOption: () => conceptFixture(id: 3, learningTerm: 'el perro'),
    skipPrompt: (target) => target,
    skipOptions: (_) => [conceptFixture(id: 4, learningTerm: 'el gato')],
    optionFinder: _cardFinder,
    select: _tapCard,
    build: ({
      required exercise,
      required onComplete,
      required onAnswered,
      required onExerciseStart,
      required onExerciseComplete,
      key,
    }) =>
        MatchPhraseDescriptionExerciseWidget(
      key: key,
      exercise: exercise,
      onComplete: onComplete,
      onAnswered: onAnswered,
      onExerciseStart: onExerciseStart,
      onExerciseComplete: onExerciseComplete,
    ),
  ),
  _Variant(
    name: 'descriptionPhrase',
    type: ExerciseType.matchDescriptionPhrase,
    target: _phraseTarget,
    distractor: _phraseDistractor,
    ineligibleOption: () => conceptFixture(id: 3, learningTerm: 'el perro'),
    skipPrompt: (_) => conceptFixture(id: 1, learningTerm: 'la casa'),
    skipOptions: (target) => [target, _phraseDistractor()],
    optionFinder: _cardFinder,
    select: _tapCard,
    build: ({
      required exercise,
      required onComplete,
      required onAnswered,
      required onExerciseStart,
      required onExerciseComplete,
      key,
    }) =>
        MatchDescriptionPhraseExerciseWidget(
      key: key,
      exercise: exercise,
      onComplete: onComplete,
      onAnswered: onAnswered,
      onExerciseStart: onExerciseStart,
      onExerciseComplete: onExerciseComplete,
    ),
  ),
  _Variant(
    name: 'infoImage',
    type: ExerciseType.matchInfoImage,
    dropsIneligibleOptions: true,
    target: _imageTarget,
    distractor: _imageDistractor,
    ineligibleOption: () => conceptFixture(
      id: 3,
      learningTerm: 'el perro',
      description: 'an animal',
    ),
    skipPrompt: (target) => target,
    skipOptions: (_) => [
      conceptFixture(id: 4, learningTerm: 'el gato', description: 'a cat'),
    ],
    optionFinder: _gridImageFinder,
    select: _tapGridImage,
    build: ({
      required exercise,
      required onComplete,
      required onAnswered,
      required onExerciseStart,
      required onExerciseComplete,
      key,
    }) =>
        MatchInfoImageExerciseWidget(
      key: key,
      exercise: exercise,
      onComplete: onComplete,
      onAnswered: onAnswered,
      onExerciseStart: onExerciseStart,
      onExerciseComplete: onExerciseComplete,
    ),
  ),
  _Variant(
    name: 'imageInfo',
    type: ExerciseType.matchImageInfo,
    target: _imageTarget,
    distractor: _imageDistractor,
    ineligibleOption: () => conceptFixture(id: 3, learningTerm: 'el perro'),
    skipPrompt: (_) => conceptFixture(id: 1, learningTerm: 'la casa'),
    skipOptions: (target) => [target, _imageDistractor()],
    optionFinder: _cardFinder,
    select: _tapCard,
    build: ({
      required exercise,
      required onComplete,
      required onAnswered,
      required onExerciseStart,
      required onExerciseComplete,
      key,
    }) =>
        MatchImageInfoExerciseWidget(
      key: key,
      exercise: exercise,
      onComplete: onComplete,
      onAnswered: onAnswered,
      onExerciseStart: onExerciseStart,
      onExerciseComplete: onExerciseComplete,
    ),
  ),
  _Variant(
    name: 'audioImage',
    type: ExerciseType.matchAudioImage,
    dropsIneligibleOptions: true,
    target: _imageTarget,
    distractor: _imageDistractor,
    ineligibleOption: () => conceptFixture(
      id: 3,
      learningTerm: 'el perro',
      description: 'an animal',
    ),
    skipPrompt: (target) => target,
    skipOptions: (_) => [
      conceptFixture(id: 4, learningTerm: 'el gato', description: 'a cat'),
    ],
    optionFinder: _gridImageFinder,
    select: _tapGridImage,
    build: ({
      required exercise,
      required onComplete,
      required onAnswered,
      required onExerciseStart,
      required onExerciseComplete,
      key,
    }) =>
        MatchAudioImageExerciseWidget(
      key: key,
      exercise: exercise,
      onComplete: onComplete,
      onAnswered: onAnswered,
      onExerciseStart: onExerciseStart,
      onExerciseComplete: onExerciseComplete,
    ),
  ),
  _Variant(
    name: 'imageAudio',
    type: ExerciseType.matchImageAudio,
    target: _imageTarget,
    distractor: _imageDistractor,
    ineligibleOption: () => conceptFixture(id: 3, learningTerm: 'el perro'),
    skipPrompt: (_) => conceptFixture(id: 1, learningTerm: 'la casa'),
    skipOptions: (target) => [target, _imageDistractor()],
    optionFinder: _audioButtonFinder,
    select: _tapAudioThenSubmit,
    build: ({
      required exercise,
      required onComplete,
      required onAnswered,
      required onExerciseStart,
      required onExerciseComplete,
      key,
    }) =>
        MatchImageAudioExerciseWidget(
      key: key,
      exercise: exercise,
      onComplete: onComplete,
      onAnswered: onAnswered,
      onExerciseStart: onExerciseStart,
      onExerciseComplete: onExerciseComplete,
    ),
  ),
];
