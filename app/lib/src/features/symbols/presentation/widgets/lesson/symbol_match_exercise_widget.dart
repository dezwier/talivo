import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_evaluation_bottom_actions.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_exercise_frame.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_font.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Reading a symbol, both ways: the symbol is shown and its sound is picked, or the sound is
/// said and its symbol is picked, from four. As a word's match, the first pick is the answer
/// (right or wrong); a wrong one is marked and the learner picks on until the right one, which
/// turns green, then Next comes.
class SymbolMatchExerciseWidget extends StatefulWidget {
  const SymbolMatchExerciseWidget({
    super.key,
    required this.exercise,
    required this.onComplete,
    this.learningLanguage,
    this.autoPlay = false,
    this.onExerciseStart,
    this.onExerciseComplete,
  });

  final Exercise exercise;
  final String? learningLanguage;
  final bool autoPlay;
  final VoidCallback onComplete;
  final void Function(Exercise exercise)? onExerciseStart;
  final void Function(Exercise exercise, ExerciseOutcome outcome, {int? hintCount, String? failureReason})?
      onExerciseComplete;

  static String optionKey(String symbolKey) => 'symbol-match-option-$symbolKey';
  static const nextKey = 'symbol-match-next';

  @override
  State<SymbolMatchExerciseWidget> createState() => _SymbolMatchExerciseWidgetState();
}

class _SymbolMatchExerciseWidgetState extends State<SymbolMatchExerciseWidget> {
  final Set<String> _wrong = {};
  bool _solved = false;

  @override
  void initState() {
    super.initState();
    widget.onExerciseStart?.call(widget.exercise);
    final task = widget.exercise.symbolTask;
    // The sound is the question: it is said at once.
    if (task != null && !task.toSound && widget.autoPlay) _say(task.card);
  }

  void _say(SymbolCard card) =>
      unawaited(SymbolAudioService.instance.play(card, learningLanguage: widget.learningLanguage ?? ''));

  void _pick(SymbolCard option) {
    final task = widget.exercise.symbolTask;
    if (task == null || _solved || _wrong.contains(option.key)) return;
    final right = option.key == task.card.key;
    final first = _wrong.isEmpty;
    unawaited(AnswerSounds.play(correct: right));
    if (first) {
      widget.onExerciseComplete
          ?.call(widget.exercise, right ? ExerciseOutcome.succeeded : ExerciseOutcome.failed);
    }
    setState(() {
      if (right) {
        _solved = true;
      } else {
        _wrong.add(option.key);
      }
    });
    // The answer is heard: the symbol picked, or the one asked once it is found.
    if (right && task.toSound) _say(task.card);
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.exercise.symbolTask;
    if (task == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SymbolExerciseFrame(
      prompt: task.toSound ? l10n.symbolMatchPickSound : l10n.symbolMatchPickSymbol,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [
            Expanded(
              flex: 5,
              child: Center(
                child: task.toSound
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          task.card.symbol,
                          style: symbolFont(TextStyle(fontSize: 120, height: 1.15, color: scheme.onSurface)),
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            task.card.sound,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          SymbolSoundButton(card: task.card, learningLanguage: widget.learningLanguage, size: 52),
                        ],
                      ),
              ),
            ),
            Expanded(
              flex: 6,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.7,
                    children: [
                      for (final option in task.cards)
                        _Option(
                          key: ValueKey<String>(SymbolMatchExerciseWidget.optionKey(option.key)),
                          label: task.toSound ? option.sound : option.symbol,
                          large: !task.toSound,
                          state: _solved && option.key == task.card.key
                              ? _OptionState.right
                              : _wrong.contains(option.key)
                                  ? _OptionState.wrong
                                  : _OptionState.open,
                          onTap: _solved ? null : () => _pick(option),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: KeyedSubtree(
        key: const ValueKey<String>(SymbolMatchExerciseWidget.nextKey),
        child: ExerciseEvaluationBottomActions(
          showMarkAsCorrect: false,
          markAsCorrectVisible: false,
          markAsCorrectInteractive: false,
          nextVisible: _solved,
          nextInteractive: _solved,
          markAsCorrectSelected: false,
          onMarkAsCorrectPressed: () {},
          onNextPressed: widget.onComplete,
        ),
      ),
    );
  }
}

enum _OptionState { open, right, wrong }

class _Option extends StatelessWidget {
  const _Option({super.key, required this.label, required this.large, required this.state, required this.onTap});

  final String label;
  final bool large;
  final _OptionState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (fill, edge, ink) = switch (state) {
      _OptionState.open => (scheme.surface, scheme.outline.withValues(alpha: 0.3), scheme.onSurface),
      _OptionState.right => (Colors.green.withValues(alpha: 0.16), Colors.green, scheme.onSurface),
      _OptionState.wrong => (
          scheme.error.withValues(alpha: 0.10),
          scheme.error.withValues(alpha: 0.6),
          scheme.onSurface.withValues(alpha: 0.45)
        ),
    };
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: state == _OptionState.open ? onTap : null,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: edge, width: 1.5),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: large
                  ? symbolFont(TextStyle(fontSize: 44, height: 1.15, color: ink))
                  : theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: ink),
            ),
          ),
        ),
      ),
    );
  }
}
