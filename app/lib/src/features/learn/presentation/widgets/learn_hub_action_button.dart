import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';

/// White outer ring + tinted inner outline and wash.
class LearnHubTileChrome {
  LearnHubTileChrome._();

  static const radius = 18.0;

  static Color fill(Color tint) =>
      Color.alphaBlend(tint.withValues(alpha: 0.16), Colors.white);

  static Color border(Color tint) => tint;

  static Color accent(Color tint) {
    final hsl = HSLColor.fromColor(tint);
    return hsl
        .withLightness((hsl.lightness * 0.72).clamp(0.28, 0.55))
        .toColor();
  }

  static Widget wrap({
    required Color fill,
    required Color border,
    required Widget child,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 18,
            spreadRadius: 1,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 6,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(radius - 1),
            border: Border.all(color: border, width: 1),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Shared Learn / Practice / Review / Create action used on the cards hub.
class LearnHubActionButton extends StatelessWidget {
  const LearnHubActionButton({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.count,
    this.titleTimeSuffix,
    this.tintColor,
    this.onPressed,
    this.isStarting = false,
    this.tutorialKey,
  });

  static const height = 86.0;

  /// Tint used by the cards-hub Learn scenario.
  static const learnTint = Color(0xFF97B68A);

  /// Tint used by the cards-hub Practice scenario and the Course Practice button.
  static const practiceTint = Color(0xFF9CC8DB);

  /// Tint used by the cards-hub Review scenario.
  static const reviewTint = Color(0xFFEACB79);

  /// Tint used by the cards-hub Create button.
  static const createTint = Color(0xFFC4B5A4);

  final IconData icon;
  final String title;
  final String subtitle;
  final int? count;
  final String? titleTimeSuffix;
  final Color? tintColor;
  final VoidCallback? onPressed;
  final bool isStarting;
  final Key? tutorialKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isWideScreen =
        MediaQuery.sizeOf(context).width >= AppTypography.wideScreenBreakpoint;
    final isEnabled = onPressed != null && !isStarting;
    final tint = tintColor ?? createTint;
    final fill = isEnabled
        ? LearnHubTileChrome.fill(tint)
        : colorScheme.surfaceContainerHighest;
    final border = isEnabled
        ? LearnHubTileChrome.border(tint)
        : colorScheme.outline.withValues(alpha: 0.28);
    final accent = isEnabled
        ? LearnHubTileChrome.accent(tint)
        : colorScheme.onSurface.withValues(alpha: 0.38);
    final foregroundColor = isEnabled
        ? colorScheme.onSurface
        : colorScheme.onSurface.withValues(alpha: 0.45);
    final labelStyle = TextStyle(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 13 : 14),
      fontWeight: FontWeight.w800,
      height: 1.15,
      color: foregroundColor,
    );
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 11 : 11.5),
      color: foregroundColor.withValues(alpha: 0.62),
      fontWeight: FontWeight.w400,
      height: 1.2,
    );
    final countStyle = labelStyle.copyWith(
      fontWeight: FontWeight.w600,
      color: foregroundColor.withValues(alpha: 0.55),
    );
    final titleTimeStyle = labelStyle.copyWith(
      fontWeight: FontWeight.w500,
      color: foregroundColor.withValues(alpha: 0.55),
    );

    return RepaintBoundary(
      key: tutorialKey,
      child: LearnHubTileChrome.wrap(
        fill: fill,
        border: border,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(LearnHubTileChrome.radius - 1),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: isStarting ? null : onPressed,
            child: SizedBox(
              height: height - 2,
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: isStarting
                    ? Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            valueColor: AlwaysStoppedAnimation<Color>(accent),
                          ),
                        ),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, size: 16, color: Colors.white),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                                text: title, style: labelStyle),
                                            if (titleTimeSuffix != null)
                                              TextSpan(
                                                text: ' $titleTimeSuffix',
                                                style: titleTimeStyle,
                                              ),
                                          ],
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (count != null) ...[
                                      const SizedBox(width: 6),
                                      Text(count.toString(), style: countStyle),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  subtitle,
                                  style: subtitleStyle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
