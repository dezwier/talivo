import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';

/// One tab of the home shell in every mode: [symbols] (the script's symbol cards and lessons),
/// [vocabulary] (Cards, Learn as they always were), [phrases] (the same for sentence cards) or
/// [theory] (the learned theory cards, the Course). Each is built the first time its mode shows
/// and then kept, so switching back finds a screen as it was left (a lesson, a scroll position).
///
/// Until the pair's mode is known ([ready]: at start, after a language switch) a pulsing
/// placeholder fills the tab and no new screen is built, so a Theory user's vocabulary Learn does
/// not start loading for nothing.
class StudyModeTabSlot extends StatefulWidget {
  const StudyModeTabSlot({
    super.key,
    required this.mode,
    required this.symbols,
    required this.vocabulary,
    required this.phrases,
    required this.theory,
    this.ready = true,
  });

  final StudyMode mode;
  final WidgetBuilder symbols;
  final WidgetBuilder vocabulary;
  final WidgetBuilder phrases;
  final WidgetBuilder theory;
  final bool ready;

  static const placeholderKey = 'study-mode-tab-placeholder';

  @override
  State<StudyModeTabSlot> createState() => _StudyModeTabSlotState();
}

class _StudyModeTabSlotState extends State<StudyModeTabSlot> {
  final Set<StudyMode> _shown = {};

  @override
  Widget build(BuildContext context) {
    if (widget.ready) _shown.add(widget.mode);
    return IndexedStack(
      index: widget.ready ? widget.mode.index : StudyMode.values.length,
      sizing: StackFit.expand,
      children: [
        for (final mode in StudyMode.values)
          if (!_shown.contains(mode))
            const SizedBox.shrink()
          else
            KeyedSubtree(
              key: ValueKey<StudyMode>(mode),
              child: switch (mode) {
                StudyMode.symbols => widget.symbols(context),
                StudyMode.vocabulary => widget.vocabulary(context),
                StudyMode.phrases => widget.phrases(context),
                StudyMode.theory => widget.theory(context),
              },
            ),
        widget.ready ? const SizedBox.shrink() : const _Placeholder(),
      ],
    );
  }
}

/// The tab's content while the mode is not known yet: a header and a block, pulsing.
class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      key: const ValueKey<String>(StudyModeTabSlot.placeholderKey),
      child: LearnPulsingPlaceholder(
        builder: (context, fill) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 40, decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(12))),
              const SizedBox(height: 16),
              Expanded(child: DecoratedBox(decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(16)))),
            ],
          ),
        ),
      ),
    );
  }
}
