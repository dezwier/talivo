import 'package:flutter/material.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_hub_tab_bar.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

enum TalksHubTab { forYou, explore, history }

class TalksHubTabBar extends StatelessWidget {
  const TalksHubTabBar({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final TalksHubTab selected;
  final ValueChanged<TalksHubTab> onChanged;

  static const height = 46.0;
  static const _inset = 3.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final track = colorScheme.brightness == Brightness.dark
        ? colorScheme.surfaceContainerHighest
        : Colors.white;
    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: track,
          borderRadius: BorderRadius.circular(height / 2),
          border: Border.all(
            color: const Color(0xFFD6D3CC),
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(_inset),
          child: Row(
            children: [
              Expanded(
                child: _TalksHubToggleSegment(
                  segmentKey: const ValueKey<String>('talks-hub-tab-for-you'),
                  label: l10n.talksTabForYou,
                  selected: selected == TalksHubTab.forYou,
                  onPressed: () => onChanged(TalksHubTab.forYou),
                ),
              ),
              Expanded(
                child: _TalksHubToggleSegment(
                  segmentKey: const ValueKey<String>('talks-hub-tab-explore'),
                  label: l10n.talksTabExplore,
                  selected: selected == TalksHubTab.explore,
                  onPressed: () => onChanged(TalksHubTab.explore),
                ),
              ),
              Expanded(
                child: _TalksHubToggleSegment(
                  segmentKey: const ValueKey<String>('talks-hub-tab-history'),
                  label: l10n.talksTabHistory,
                  selected: selected == TalksHubTab.history,
                  onPressed: () => onChanged(TalksHubTab.history),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TalksHubToggleSegment extends StatelessWidget {
  const _TalksHubToggleSegment({
    required this.segmentKey,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final Key segmentKey;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = selected ? Colors.white : const Color(0xFF6E6A64);
    return Semantics(
      key: segmentKey,
      container: true,
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? kCardsHubToggleGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(15),
              fontWeight: FontWeight.w600,
              height: 1.1,
              color: selected
                  ? Colors.white
                  : foreground.withValues(
                      alpha:
                          colorScheme.brightness == Brightness.dark ? 0.78 : 1,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
