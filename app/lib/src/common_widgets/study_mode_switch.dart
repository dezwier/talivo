import 'package:flutter/material.dart';

import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The top bar's "Vocabulary | Theory" switch: two equal segments on a translucent track, the
/// picked one on a white thumb that slides over. Made for the dark top bar (light and dark theme).
/// The track is [height] high; taps land on the whole [hitHeight] (the left half Vocabulary, the
/// right half Theory).
class StudyModeSwitch extends StatelessWidget {
  const StudyModeSwitch({super.key, required this.mode, required this.onChanged});

  final StudyMode mode;
  final ValueChanged<StudyMode> onChanged;

  static const height = 30.0;

  /// The height that takes taps: the top bar's.
  static const hitHeight = 42.0;
  static const _duration = Duration(milliseconds: 220);
  static const _thumbInk = Color(0xFF2E3330);

  static String segmentKey(StudyMode mode) => 'study-mode-${mode.name}';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    String label(StudyMode mode) => switch (mode) {
          StudyMode.vocabulary => l10n.studyModeVocabulary,
          StudyMode.theory => l10n.studyModeTheory,
        };
    return Semantics(
      container: true,
      label: l10n.studyModeSwitchLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final width = context.size?.width ?? 0;
          onChanged(details.localPosition.dx < width / 2 ? StudyMode.vocabulary : StudyMode.theory);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: (hitHeight - height) / 2),
          child: SizedBox(
            height: height,
            child: IntrinsicWidth(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(height / 2),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 0.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Stack(
                    children: [
                      AnimatedAlign(
                        duration: _duration,
                        curve: Curves.easeOutCubic,
                        alignment: mode == StudyMode.vocabulary ? Alignment.centerLeft : Alignment.centerRight,
                        child: FractionallySizedBox(
                          widthFactor: 0.5,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(height / 2),
                              boxShadow: const [
                                BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final each in StudyMode.values)
                            Expanded(
                              child: _Segment(label: label(each), mode: each, selected: each == mode, onTap: onChanged),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One segment's label; screen readers get it as a button of the group.
class _Segment extends StatelessWidget {
  const _Segment({required this.label, required this.mode, required this.selected, required this.onTap});

  final String label;
  final StudyMode mode;
  final bool selected;
  final ValueChanged<StudyMode> onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: ValueKey<String>(StudyModeSwitch.segmentKey(mode)),
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      onTap: () => onTap(mode),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: StudyModeSwitch._duration,
            // Merged into the inherited style: the app's font stays.
            style: DefaultTextStyle.of(context).style.merge(TextStyle(
                  fontSize: 13,
                  height: 1.1,
                  letterSpacing: 0.1,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? StudyModeSwitch._thumbInk : Colors.white.withValues(alpha: 0.86),
                )),
            child: Text(label, maxLines: 1, softWrap: false),
          ),
        ),
      ),
    );
  }
}
