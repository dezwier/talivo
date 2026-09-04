import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';

/// Shared tile chrome for cards-hub actions and Course chips.
class LearnHubTileChrome {
  LearnHubTileChrome._();

  /// Matches the Course path card so hub tiles share one silhouette.
  static const radius = 12.0;

  /// Readable elevation for hub cards (path, session, shortcuts).
  static List<BoxShadow> get shadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.10),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
      ];

  static List<Color> wash(
    Color tint,
    Color surface, {
    required bool enabled,
    Color? disabledFill,
    double strength = 1,
  }) {
    if (!enabled) {
      final fill = disabledFill ?? surface;
      return [fill, fill];
    }
    final s = strength.clamp(0.0, 1.0);
    return [
      Color.alphaBlend(tint.withValues(alpha: 0.26 * s), surface),
      Color.alphaBlend(tint.withValues(alpha: 0.08 * s), surface),
    ];
  }

  static Color edge(
    Color tint,
    ColorScheme scheme, {
    required bool enabled,
    double strength = 1,
  }) {
    if (!enabled) {
      return scheme.outline.withValues(alpha: 0.22);
    }
    final mix =
        scheme.brightness == Brightness.dark ? scheme.surface : Colors.white;
    return Color.alphaBlend(
      tint.withValues(alpha: 0.48 * strength.clamp(0.0, 1.0)),
      mix,
    );
  }

  static Color accent(Color tint) {
    final hsl = HSLColor.fromColor(tint);
    return hsl
        .withSaturation((hsl.saturation * 0.92).clamp(0.0, 1.0))
        .withLightness((hsl.lightness * 0.68).clamp(0.30, 0.52))
        .toColor();
  }

  static Widget wrap({
    required List<Color> fill,
    required Color border,
    required Widget child,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: fill.length >= 2 ? fill : [fill.first, fill.first],
        ),
        border: Border.all(color: border, width: 1),
        boxShadow: shadow,
      ),
      child: child,
    );
  }

  /// Neutral outline used by photo-backed and surface hub cards.
  static Color outline(ColorScheme scheme, {required bool enabled}) {
    return scheme.outline.withValues(alpha: enabled ? 0.14 : 0.10);
  }

  /// Radius, border, and shadow around clipped content such as a photo fill.
  static Widget clip({
    required Color border,
    required Widget child,
    Color? color,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: color,
        boxShadow: shadow,
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: border),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: child,
        ),
      ),
    );
  }
}

/// Circular chevron used on hub mini-cards (Learn / Practice / catalog / favorites).
class LearnHubCardCaret extends StatelessWidget {
  const LearnHubCardCaret({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.92),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Icon(
        Icons.chevron_right_rounded,
        size: 18,
        color: enabled
            ? scheme.onSurface.withValues(alpha: 0.55)
            : scheme.onSurface.withValues(alpha: 0.28),
      ),
    );
  }
}

/// Filled circular glyph used on hub mini-cards (Learn / Practice / catalog / favorites).
class LearnHubIconWell extends StatelessWidget {
  const LearnHubIconWell({
    super.key,
    required this.icon,
    required this.accent,
    this.size = 36,
    this.iconSize = 18,
  });

  final IconData icon;
  final Color accent;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accent,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.28),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(icon, size: iconSize, color: Colors.white),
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

  static const height = 56.0;

  /// Tint used by the cards-hub Learn scenario.
  static const learnTint = Color(0xFF97B68A);

  /// Tint used by the cards-hub Practice scenario and the Course Practice button.
  static const practiceTint = Color(0xFF9CC8DB);

  /// Soft pastel gold for Cards review and Talks free-talk landscape cards.
  static const reviewTint = Color(0xFFE2D4A0);

  /// Tint used by the cards-hub Create button.
  static const createTint = Color(0xFFB0B4BA);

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
    final accent = isEnabled
        ? LearnHubTileChrome.accent(tint)
        : colorScheme.onSurface.withValues(alpha: 0.38);
    final foregroundColor = isEnabled
        ? colorScheme.onSurface
        : colorScheme.onSurface.withValues(alpha: 0.45);
    final labelStyle = TextStyle(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 13 : 13.5),
      fontWeight: FontWeight.w700,
      height: 1.15,
      letterSpacing: -0.1,
      color: foregroundColor,
    );
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 10.5 : 11),
      color: foregroundColor.withValues(alpha: 0.58),
      fontWeight: FontWeight.w400,
      height: 1.25,
    );
    final countStyle = labelStyle.copyWith(
      fontWeight: FontWeight.w600,
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 12 : 12.5),
      color: accent.withValues(alpha: isEnabled ? 0.92 : 0.55),
    );
    final titleTimeStyle = labelStyle.copyWith(
      fontWeight: FontWeight.w500,
      color: foregroundColor.withValues(alpha: 0.52),
    );

    return RepaintBoundary(
      key: tutorialKey,
      child: LearnHubTileChrome.wrap(
        fill: LearnHubTileChrome.wash(
          tint,
          colorScheme.surface,
          enabled: isEnabled,
          disabledFill: colorScheme.surfaceContainerHighest,
        ),
        border: LearnHubTileChrome.edge(
          tint,
          colorScheme,
          enabled: isEnabled,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: isStarting ? null : onPressed,
            child: SizedBox(
              height: height,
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
                          _HubIconWell(
                            icon: icon,
                            accent: accent,
                            enabled: isEnabled,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: titleTimeSuffix == null
                                          ? Text(
                                              title,
                                              style: labelStyle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            )
                                          : Text.rich(
                                              TextSpan(
                                                children: [
                                                  TextSpan(
                                                    text: title,
                                                    style: labelStyle,
                                                  ),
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
                                    if (count != null && count! > 0) ...[
                                      const SizedBox(width: 6),
                                      Text(count.toString(), style: countStyle),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  style: subtitleStyle,
                                  maxLines: 1,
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

class _HubIconWell extends StatelessWidget {
  const _HubIconWell({
    required this.icon,
    required this.accent,
    required this.enabled,
  });

  final IconData icon;
  final Color accent;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final top = Color.lerp(accent, Colors.white, enabled ? 0.22 : 0.08)!;
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, accent],
        ),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.28),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Icon(icon, size: 15, color: Colors.white),
    );
  }
}
