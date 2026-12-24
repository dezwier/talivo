import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_exercise_phase_layout.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_flip_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The frame of a symbol exercise: a short [prompt], the [body] in the room that is left, and
/// the [actions] at the bottom, where every lesson exercise has its buttons.
class SymbolExerciseFrame extends StatelessWidget {
  const SymbolExerciseFrame({super.key, this.prompt, required this.body, this.actions});

  final String? prompt;
  final Widget body;

  /// 48 high; null leaves the room of the lesson's own Next button.
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: kLessonCardTopSpacing),
        if (prompt != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
            child: Text(
              prompt!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        Expanded(child: body),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(height: 48, child: actions),
        ),
      ],
    );
  }
}

/// A round button that says a symbol; nothing for a silent one.
class SymbolSoundButton extends StatelessWidget {
  const SymbolSoundButton({super.key, required this.card, required this.learningLanguage, this.size = 44});

  final SymbolCard card;
  final String? learningLanguage;
  final double size;

  static const buttonKey = 'symbol-sound';

  @override
  Widget build(BuildContext context) {
    if (card.silent) return SizedBox(height: size);
    return IconButton.filledTonal(
      key: const ValueKey<String>(buttonKey),
      tooltip: AppLocalizations.of(context)!.symbolPlaySound,
      iconSize: size * 0.5,
      constraints: BoxConstraints.tightFor(width: size, height: size),
      onPressed: () => SymbolAudioService.instance.play(card, learningLanguage: learningLanguage ?? ''),
      icon: const Icon(Icons.volume_up_rounded),
    );
  }
}

/// The symbol's own card in a lesson, as a word's lesson shows the word's card: the card of the
/// Cards tab ([SymbolFlipCard]), turned by a tap or a drag. A new symbol opens on its front; an
/// answered one on its explanation ([answered]), the answer itself.
class SymbolLessonCard extends StatelessWidget {
  const SymbolLessonCard({super.key, required this.task, this.learningLanguage, this.answered = false, this.say = false});

  final SymbolTask task;
  final String? learningLanguage;
  final bool answered;

  /// Whether the symbol is said as the card shows.
  final bool say;

  static const cardKey = 'symbol-lesson-card';

  @override
  Widget build(BuildContext context) => Padding(
        key: const ValueKey<String>(cardKey),
        padding: kLessonDictionaryCardOuterPadding,
        child: SymbolFlipCard(
          card: task.card,
          learningLanguage: learningLanguage,
          look: task.look ?? const SymbolCardLook(),
          firstSide: answered ? SymbolCardSide.explanation : SymbolCardSide.immersion,
          sayOnOpen: say,
        ),
      );
}
