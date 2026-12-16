import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/hub_in_place_text.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';

/// The large session card's ground on the Learn and Course tabs: avatar-style art
/// ([AvatarStyleBackdrop]), tinted, hidden on the left and faded in on the right.
class CourseHubLandscapeCard extends StatelessWidget {
  const CourseHubLandscapeCard({
    super.key,
    required this.tint,
    required this.child,
    this.artSeed = 0,
    this.enabled = true,
    this.tintArt = true,
    this.padding = const EdgeInsets.fromLTRB(16, 18, 16, 16),
  });

  static const radius = LearnHubTileChrome.radius;

  final Color tint;
  final Widget child;

  /// Picks the art ([AvatarStyleBackdrop.seed]); the same seed, the same art.
  final int artSeed;
  final bool enabled;

  /// When false, the art keeps its own colors and only the left→right fade
  /// is applied.
  final bool tintArt;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = Color.alphaBlend(
      tint.withValues(alpha: enabled ? 0.32 : 0.12),
      scheme.surface,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: fill,
        boxShadow: LearnHubTileChrome.shadow,
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: scheme.outline.withValues(alpha: enabled ? 0.14 : 0.10),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Stack(
            children: [
              Positioned.fill(
                child: _CourseHubLandscapeFade(
                  tint: tint,
                  fill: fill,
                  artSeed: artSeed,
                  enabled: enabled,
                  tintArt: tintArt,
                ),
              ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// The art hidden on the left and theme-tinted on the right.
class _CourseHubLandscapeFade extends StatelessWidget {
  const _CourseHubLandscapeFade({
    required this.tint,
    required this.fill,
    required this.artSeed,
    required this.enabled,
    required this.tintArt,
  });

  final Color tint;
  final Color fill;
  final int artSeed;
  final bool enabled;
  final bool tintArt;

  @override
  Widget build(BuildContext context) {
    Widget image = AvatarStyleBackdrop(seed: artSeed);
    if (tintArt) {
      image = ColorFiltered(
        colorFilter: ColorFilter.mode(
          tint,
          BlendMode.color,
        ),
        child: Opacity(
          opacity: enabled ? 0.70 : 0.32,
          child: image,
        ),
      );
    } else {
      image = Opacity(
        opacity: enabled ? 1 : 0.45,
        child: image,
      );
    }
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  fill,
                  fill,
                  fill.withValues(alpha: 0.62),
                  fill.withValues(alpha: 0.28),
                ],
                stops: const [0.0, 0.42, 0.70, 1.0],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CourseHubCtaButton extends StatelessWidget {
  const CourseHubCtaButton({
    super.key,
    required this.label,
    required this.accent,
    required this.enabled,
    required this.isStarting,
    required this.onPressed,
    this.buttonKey,
    this.expanded = false,
    this.compact = false,
  });

  /// Continue-lesson expanded CTA vertical padding (each side).
  static const double expandedVerticalPadding = 13;

  /// Start-practice compact CTA — 8px shorter than Continue overall.
  static const double compactVerticalPadding = 9;

  /// Total height for compact hub actions (practice / favorites / catalog).
  static const double compactHeight = compactVerticalPadding * 2 + 20;

  final String label;
  final Color accent;
  final bool enabled;
  final bool isStarting;
  final VoidCallback? onPressed;
  final Key? buttonKey;
  final bool expanded;

  /// When [expanded], use the shorter practice height instead of Continue.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    final verticalPadding = expanded
        ? (compact ? compactVerticalPadding : expandedVerticalPadding)
        : 8.0;
    final button = Material(
      color: enabled ? accent : accent.withValues(alpha: 0.35),
      borderRadius: radius,
      child: InkWell(
        key: buttonKey,
        onTap: isStarting ? null : onPressed,
        borderRadius: radius,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: verticalPadding,
          ),
          child: isStarting
              ? SizedBox(
                  height: expanded ? 20 : 16,
                  width: expanded ? double.infinity : 72,
                  child: const HubInPlaceButtonLoader(
                    color: Colors.white,
                  ),
                )
              : expanded
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: AppTypography.scaleFontSize(14),
                            ),
                          ),
                        ),
                        const Positioned(
                          right: 0,
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: AppTypography.scaleFontSize(13),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ],
                    ),
        ),
      ),
    );
    if (!expanded) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}

Color courseHubAccent(Color tint,
    {required bool enabled, ColorScheme? scheme}) {
  if (enabled) return LearnHubTileChrome.accent(tint);
  return (scheme?.onSurface ?? Colors.black).withValues(alpha: 0.38);
}
