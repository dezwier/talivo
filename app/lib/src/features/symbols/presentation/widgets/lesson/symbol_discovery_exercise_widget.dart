import 'dart:async';

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_exercise_frame.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_tile.dart';

/// A new symbol in a lesson, as a word's discovery: the symbol large, its sound (said once it
/// shows, and again on the speaker) and a word that uses it. The lesson's shared Next button
/// floats below (the carousel records the discovery when it is tapped).
class SymbolDiscoveryExerciseWidget extends StatefulWidget {
  const SymbolDiscoveryExerciseWidget({
    super.key,
    required this.exercise,
    this.learningLanguage,
    this.autoPlay = false,
    this.onExerciseStart,
  });

  final Exercise exercise;
  final String? learningLanguage;
  final bool autoPlay;
  final void Function(Exercise exercise)? onExerciseStart;

  static const symbolKey = 'symbol-discovery-symbol';

  @override
  State<SymbolDiscoveryExerciseWidget> createState() => _SymbolDiscoveryExerciseWidgetState();
}

class _SymbolDiscoveryExerciseWidgetState extends State<SymbolDiscoveryExerciseWidget> {
  @override
  void initState() {
    super.initState();
    widget.onExerciseStart?.call(widget.exercise);
    final card = widget.exercise.symbolTask?.card;
    if (widget.autoPlay && card != null) {
      unawaited(SymbolAudioService.instance.play(card, learningLanguage: widget.learningLanguage ?? ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.exercise.symbolTask?.card;
    if (card == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final example = card.example;
    return SymbolExerciseFrame(
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outline.withValues(alpha: 0.2)),
          ),
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    card.symbol,
                    key: const ValueKey<String>(SymbolDiscoveryExerciseWidget.symbolKey),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 132, height: 1.15, color: scheme.onSurface),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    card.sound,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  SymbolSoundButton(card: card, learningLanguage: widget.learningLanguage, size: 52),
                  if (example != null) ...[
                    const SizedBox(height: 20),
                    Divider(color: scheme.outline.withValues(alpha: 0.2)),
                    const SizedBox(height: 12),
                    Text(example.text, style: theme.textTheme.headlineMedium),
                    if (example.romanization.isNotEmpty)
                      Text(
                        example.romanization,
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    if (example.meaning != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(example.meaning!, style: theme.textTheme.bodyLarge),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The lesson's new symbols together, before they are asked: a tile each, which says its symbol
/// when tapped. The lesson's shared Next button floats below.
class SymbolSummaryExerciseWidget extends StatelessWidget {
  const SymbolSummaryExerciseWidget({super.key, required this.exercise, this.learningLanguage});

  final Exercise exercise;
  final String? learningLanguage;

  @override
  Widget build(BuildContext context) {
    final cards = exercise.symbolTask?.cards ?? const [];
    return SymbolExerciseFrame(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final card in cards)
                  SymbolTile(
                    key: ValueKey<String>('symbol-summary-${card.key}'),
                    card: card,
                    size: 140,
                    onTap: () => SymbolAudioService.instance.play(card, learningLanguage: learningLanguage ?? ''),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
