import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_board.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';

/// Shared landscape wash used by the Course next-step and practice cards.
class CourseHubLandscapeCard extends StatelessWidget {
  const CourseHubLandscapeCard({
    super.key,
    required this.tint,
    required this.child,
    this.cefr,
    this.enabled = true,
    this.padding = const EdgeInsets.fromLTRB(16, 18, 16, 16),
  });

  static const radius = 20.0;

  final Color tint;
  final Widget child;
  final String? cefr;
  final bool enabled;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surface = scheme.surface;
    final wash = enabled ? 0.32 : 0.12;
    final landscape = enabled ? 0.34 : 0.16;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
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
                child: CourseGoosePathBackground(
                  cefr: cefr,
                  opacity: landscape,
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.alphaBlend(
                          tint.withValues(alpha: wash),
                          surface,
                        ),
                        Color.alphaBlend(
                          tint.withValues(alpha: wash * 0.28),
                          surface,
                        ),
                      ],
                    ),
                  ),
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
  });

  final String label;
  final Color accent;
  final bool enabled;
  final bool isStarting;
  final VoidCallback? onPressed;
  final Key? buttonKey;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(expanded ? 16 : 20);
    final button = Material(
      color: enabled ? accent : accent.withValues(alpha: 0.35),
      borderRadius: radius,
      child: InkWell(
        key: buttonKey,
        onTap: isStarting ? null : onPressed,
        borderRadius: radius,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: expanded ? 16 : 16,
            vertical: expanded ? 13 : 8,
          ),
          child: isStarting
              ? SizedBox(
                  height: expanded ? 20 : 16,
                  width: expanded ? double.infinity : 16,
                  child: const Center(
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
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
