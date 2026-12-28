import 'package:flutter/material.dart';

import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The top bar's "Symbols | Words | Phrases | Rules" switch: one equal segment per mode the
/// language pair has ([modes], two to four), on a translucent track, the picked one on a thumb that slides
/// over (white in the light theme, a raised grey in the dark), as Apple's segmented control.
/// Three or four segments sit tighter, and a label too wide for its segment shrinks to fit.
/// The track is [height] high; taps land on the whole [hitHeight], each on the segment under it.
class StudyModeSwitch extends StatelessWidget {
  const StudyModeSwitch({super.key, required this.mode, required this.modes, required this.onChanged});

  final StudyMode mode;

  /// The modes to pick from, in the order shown.
  final List<StudyMode> modes;
  final ValueChanged<StudyMode> onChanged;

  static const height = 36.0;

  /// The height that takes taps: the top bar's.
  static const hitHeight = 42.0;
  static const _duration = Duration(milliseconds: 220);
  static const _thumbInk = Color(0xFF2E3330);
  static const _darkThumb = Color(0xFF5B5B60);

  static bool _dark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  static String segmentKey(StudyMode mode) => 'study-mode-${mode.name}';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ink = Theme.of(context).colorScheme.onSurface;
    final dark = _dark(context);
    String label(StudyMode mode) => switch (mode) {
          StudyMode.symbols => l10n.studyModeSymbols,
          StudyMode.vocabulary => l10n.studyModeVocabulary,
          StudyMode.phrases => l10n.studyModePhrases,
          StudyMode.theory => l10n.studyModeTheory,
        };
    final count = modes.length;
    final picked = modes.indexOf(mode).clamp(0, count - 1);
    return Semantics(
      container: true,
      label: l10n.studyModeSwitchLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final width = context.size?.width ?? 0;
          if (width <= 0) return;
          final index = (details.localPosition.dx * count / width).floor().clamp(0, count - 1);
          onChanged(modes[index]);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: (hitHeight - height) / 2),
          child: SizedBox(
            height: height,
            child: IntrinsicWidth(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: dark ? 0.12 : 0.07),
                  borderRadius: BorderRadius.circular(height / 2),
                  border: Border.all(color: ink.withValues(alpha: 0.08), width: 0.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2.5),
                  child: Stack(
                    children: [
                      AnimatedAlign(
                        duration: _duration,
                        curve: Curves.easeOutCubic,
                        alignment: Alignment(count < 2 ? 0 : -1 + 2 * picked / (count - 1), 0),
                        child: FractionallySizedBox(
                          widthFactor: 1 / count,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: dark ? _darkThumb : Colors.white,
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
                          for (final each in modes)
                            Expanded(
                              child: _Segment(
                                label: label(each),
                                mode: each,
                                selected: each == mode,
                                padding: count > 2 ? 8 : 16,
                                onTap: onChanged,
                              ),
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
  const _Segment({
    required this.label,
    required this.mode,
    required this.selected,
    required this.padding,
    required this.onTap,
  });

  final String label;
  final StudyMode mode;
  final bool selected;

  /// On each side of the label.
  final double padding;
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
        padding: EdgeInsets.symmetric(horizontal: padding),
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: StudyModeSwitch._duration,
            // Merged into the inherited style: the app's font stays.
            style: DefaultTextStyle.of(context).style.merge(TextStyle(
                  fontSize: 15,
                  height: 1.1,
                  letterSpacing: 0.1,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected && !StudyModeSwitch._dark(context)
                      ? StudyModeSwitch._thumbInk
                      : Theme.of(context).colorScheme.onSurface.withValues(alpha: selected ? 1 : 0.72),
                )),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, softWrap: false)),
          ),
        ),
      ),
    );
  }
}
