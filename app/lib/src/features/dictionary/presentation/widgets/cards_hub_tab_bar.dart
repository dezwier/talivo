import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

enum CardsHubTab { learn, myCards }

/// Two large Learn / My cards selectors at the top of the Cards screen.
class CardsHubTabBar extends StatelessWidget {
  const CardsHubTabBar({
    super.key,
    required this.selected,
    required this.onChanged,
    this.cardCount,
  });

  final CardsHubTab selected;
  final ValueChanged<CardsHubTab> onChanged;
  final int? cardCount;

  static const height = 64.0;
  static const gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(
              child: _CardsHubTabButton(
                tabKey: const ValueKey<String>('cards-hub-tab-learn'),
                icon: Icons.school_rounded,
                label: l10n.navLearn,
                tint: LearnHubActionButton.learnTint,
                selected: selected == CardsHubTab.learn,
                onPressed: () => onChanged(CardsHubTab.learn),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: _CardsHubTabButton(
                tabKey: const ValueKey<String>('cards-hub-tab-my-cards'),
                icon: Icons.view_carousel_rounded,
                label: l10n.cardsMyCards,
                count: cardCount,
                tint: LearnHubActionButton.practiceTint,
                selected: selected == CardsHubTab.myCards,
                onPressed: () => onChanged(CardsHubTab.myCards),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardsHubTabButton extends StatelessWidget {
  const _CardsHubTabButton({
    required this.tabKey,
    required this.icon,
    required this.label,
    required this.tint,
    required this.selected,
    required this.onPressed,
    this.count,
  });

  final Key tabKey;
  final IconData icon;
  final String label;
  final int? count;
  final Color tint;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isWideScreen =
        MediaQuery.sizeOf(context).width >= AppTypography.wideScreenBreakpoint;
    final accent = selected
        ? LearnHubTileChrome.accent(tint)
        : colorScheme.onSurface.withValues(alpha: 0.42);
    final foreground = selected
        ? colorScheme.onSurface
        : colorScheme.onSurface.withValues(alpha: 0.58);
    final labelStyle = TextStyle(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 16 : 16.5),
      fontWeight: FontWeight.w800,
      height: 1.15,
      letterSpacing: -0.2,
      color: foreground,
    );
    final countStyle = labelStyle.copyWith(
      fontWeight: FontWeight.w600,
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 13 : 13.5),
      color: accent.withValues(alpha: selected ? 0.92 : 0.55),
    );

    return Semantics(
      key: tabKey,
      container: true,
      button: true,
      selected: selected,
      label: label,
      child: LearnHubTileChrome.wrap(
        fill: LearnHubTileChrome.wash(
          tint,
          colorScheme.surface,
          enabled: true,
          strength: selected ? 1 : 0.28,
        ),
        border: LearnHubTileChrome.edge(
          tint,
          colorScheme,
          enabled: true,
          strength: selected ? 1 : 0.35,
        ),
        glow: selected ? tint : null,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                children: [
                  _TabIconWell(
                    icon: icon,
                    accent: accent,
                    selected: selected,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: labelStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (count != null && count! > 0) ...[
                    const SizedBox(width: 6),
                    Text(count.toString(), style: countStyle),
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

class _TabIconWell extends StatelessWidget {
  const _TabIconWell({
    required this.icon,
    required this.accent,
    required this.selected,
  });

  final IconData icon;
  final Color accent;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final top = Color.lerp(accent, Colors.white, selected ? 0.22 : 0.12)!;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, accent],
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.28),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Icon(icon, size: 20, color: Colors.white),
    );
  }
}
