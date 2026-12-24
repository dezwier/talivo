import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_exercise_frame.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_tile.dart';

/// A new symbol in a lesson, as a word's discovery: its card of the Cards tab, to turn (the
/// symbol, said once it shows, and a word written with it; on its back its sound and the word
/// read and translated). The lesson's shared Next button floats below (the carousel records the
/// discovery when it is tapped).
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
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.exercise.symbolTask;
    if (task == null) return const SizedBox.shrink();
    return SymbolExerciseFrame(
      body: KeyedSubtree(
        key: const ValueKey<String>(SymbolDiscoveryExerciseWidget.symbolKey),
        child: SymbolLessonCard(task: task, learningLanguage: widget.learningLanguage, say: widget.autoPlay),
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
