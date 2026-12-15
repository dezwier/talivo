import 'package:flutter/material.dart';

/// Which side of a [TutorialStepCard] points at its highlighted target.
enum TutorialCardPointer { none, up, down }

/// The card of one tour or tips step: progress dots, an optional headline,
/// the message, and Back / Next (or Done) buttons. Fades and lifts in.
class TutorialStepCard extends StatelessWidget {
  const TutorialStepCard({
    super.key,
    required this.title,
    required this.body,
    required this.stepIndex,
    required this.stepCount,
    required this.nextLabel,
    required this.previousLabel,
    required this.isLast,
    required this.onNext,
    this.onPrevious,
    this.pointer = TutorialCardPointer.none,
    this.pointerX,
  });

  /// The headline, when the step's message has one (its first paragraph).
  final String? title;
  final String body;
  final int stepIndex;
  final int stepCount;
  final String nextLabel;
  final String previousLabel;
  final bool isLast;
  final VoidCallback onNext;
  final VoidCallback? onPrevious;

  /// The notch towards the target: on top ([TutorialCardPointer.up]) or at
  /// the bottom ([TutorialCardPointer.down]).
  final TutorialCardPointer pointer;

  /// The notch's centre, from the card's left edge.
  final double? pointerX;

  static const double radius = 24;
  static const double pointerHeight = 9;
  static const double _pointerHalfWidth = 11;

  /// White in light mode; in dark mode a step above the surface, so the card
  /// lifts off the dimmed screen.
  static Color backgroundOf(ThemeData theme) {
    final scheme = theme.colorScheme;
    if (theme.brightness == Brightness.light) return scheme.surface;
    return Color.alphaBlend(
      scheme.onSurface.withValues(alpha: 0.08),
      scheme.surface,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = backgroundOf(theme);
    final hasTitle = title != null && title!.isNotEmpty;
    final bodyStyle = theme.textTheme.bodyLarge?.copyWith(
      height: 1.45,
      color: scheme.onSurface.withValues(alpha: hasTitle ? 0.74 : 0.9),
    );

    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
        border: theme.brightness == Brightness.dark
            ? Border.all(color: scheme.onSurface.withValues(alpha: 0.08))
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stepCount > 1) ...[
              _StepDots(index: stepIndex, count: stepCount),
              const SizedBox(height: 16),
            ],
            if (hasTitle) ...[
              Text(
                title!,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Text(body, style: bodyStyle),
            const SizedBox(height: 18),
            Row(
              children: [
                if (onPrevious != null)
                  TextButton(
                    onPressed: onPrevious,
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.onSurface.withValues(alpha: 0.6),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 46),
                      textStyle: theme.textTheme.titleSmall,
                    ),
                    child: Text(previousLabel),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: onNext,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.fromLTRB(22, 0, 16, 0),
                    shape: const StadiumBorder(),
                    textStyle: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(nextLabel),
                      const SizedBox(width: 6),
                      Icon(
                        isLast
                            ? Icons.check_rounded
                            : Icons.arrow_forward_rounded,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    final notch = pointer == TutorialCardPointer.none
        ? null
        : LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final x = (pointerX ?? width / 2).clamp(
                radius + _pointerHalfWidth,
                width - radius - _pointerHalfWidth,
              );
              return SizedBox(
                height: pointerHeight,
                width: width,
                child: CustomPaint(
                  painter: _NotchPainter(
                    color: background,
                    centerX: x,
                    up: pointer == TutorialCardPointer.up,
                  ),
                ),
              );
            },
          );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(
            0,
            (1 - t) * (pointer == TutorialCardPointer.up ? -10 : 10),
          ),
          child: child,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pointer == TutorialCardPointer.up) notch!,
          card,
          if (pointer == TutorialCardPointer.down) notch!,
        ],
      ),
    );
  }
}

/// Where the reader is: a long dot for this step, small ones for the rest.
class _StepDots extends StatelessWidget {
  const _StepDots({required this.index, required this.count});

  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      label: '${index + 1} / $count',
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.only(right: 6),
                width: i == index ? 22 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: i <= index
                      ? onSurface.withValues(alpha: i == index ? 0.85 : 0.35)
                      : onSurface.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NotchPainter extends CustomPainter {
  _NotchPainter({
    required this.color,
    required this.centerX,
    required this.up,
  });

  final Color color;
  final double centerX;
  final bool up;

  @override
  void paint(Canvas canvas, Size size) {
    const half = TutorialStepCard._pointerHalfWidth;
    final h = size.height;
    // A soft triangle: rounded tip, flaring into the card edge.
    final path = up
        ? (Path()
          ..moveTo(centerX - half, h + 0.5)
          ..quadraticBezierTo(centerX - 3, 1, centerX, 0)
          ..quadraticBezierTo(centerX + 3, 1, centerX + half, h + 0.5)
          ..close())
        : (Path()
          ..moveTo(centerX - half, -0.5)
          ..quadraticBezierTo(centerX - 3, h - 1, centerX, h)
          ..quadraticBezierTo(centerX + 3, h - 1, centerX + half, -0.5)
          ..close());
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _NotchPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.centerX != centerX ||
      oldDelegate.up != up;
}
