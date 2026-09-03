import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';

class CourseShortcutCard extends StatelessWidget {
  const CourseShortcutCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onPressed,
    this.tint,
    this.trailing,
  });

  static const radius = LearnHubTileChrome.radius;

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onPressed;
  final Color? tint;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cardTint = tint;
    final cream = Color.alphaBlend(
      const Color(0xFFEDE6D6).withValues(
        alpha: scheme.brightness == Brightness.dark ? 0.10 : 0.55,
      ),
      scheme.surface,
    );
    final inner = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    LearnHubIconWell(
                      icon: icon,
                      accent: iconColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.55),
                              fontWeight: FontWeight.w500,
                              height: 1.2,
                              fontSize: AppTypography.scaleFontSize(12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 4),
                      trailing!,
                    ],
                  ],
                ),
              ),
              const Positioned(
                right: 0,
                bottom: 0,
                child: LearnHubCardCaret(),
              ),
            ],
          ),
        ),
      ),
    );
    if (cardTint != null) {
      return LearnHubTileChrome.wrap(
        fill: LearnHubTileChrome.wash(cardTint, scheme.surface, enabled: true),
        border: LearnHubTileChrome.edge(cardTint, scheme, enabled: true),
        child: inner,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: cream,
        border: Border.all(
          color: scheme.outline.withValues(alpha: 0.14),
        ),
        boxShadow: LearnHubTileChrome.shadow,
      ),
      child: inner,
    );
  }
}
