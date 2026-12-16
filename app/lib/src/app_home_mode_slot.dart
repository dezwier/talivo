import 'package:flutter/widgets.dart';

import 'package:archipelago/src/features/shared/domain/study_mode.dart';

/// One tab of the home shell in both modes: [vocabulary] (Cards, Learn as they always were) or
/// [theory] (the learned theory cards, the Course). Each is built the first time its mode shows
/// and then kept, so switching back finds a screen as it was left (a lesson, a scroll position).
class StudyModeTabSlot extends StatefulWidget {
  const StudyModeTabSlot({super.key, required this.mode, required this.vocabulary, required this.theory});

  final StudyMode mode;
  final WidgetBuilder vocabulary;
  final WidgetBuilder theory;

  @override
  State<StudyModeTabSlot> createState() => _StudyModeTabSlotState();
}

class _StudyModeTabSlotState extends State<StudyModeTabSlot> {
  final Set<StudyMode> _shown = {};

  @override
  Widget build(BuildContext context) {
    _shown.add(widget.mode);
    return IndexedStack(
      index: widget.mode.index,
      sizing: StackFit.expand,
      children: [
        for (final mode in StudyMode.values)
          if (!_shown.contains(mode))
            const SizedBox.shrink()
          else
            KeyedSubtree(
              key: ValueKey<StudyMode>(mode),
              child: mode == StudyMode.vocabulary ? widget.vocabulary(context) : widget.theory(context),
            ),
      ],
    );
  }
}
