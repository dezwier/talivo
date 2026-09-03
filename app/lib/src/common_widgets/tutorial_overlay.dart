import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Shared configuration for a single tutorial run.
///
/// When [hasIntro] is true (default), [messages] starts with an unhighlighted
/// intro, then one message per [keys] element. When false, step 0 highlights
/// `keys[0]` and [messages] length must match [keys].
/// [inflates]: optional inflate amount per key (defaults to 8.0). Length must
/// match [keys].
class TutorialStepConfig {
  final List<String> messages;
  final List<GlobalKey> keys;
  final List<double>? inflates;
  final bool hasIntro;

  const TutorialStepConfig({
    required this.messages,
    required this.keys,
    this.inflates,
    this.hasIntro = true,
  });

  int get stepCount => messages.length;
}

/// Builds an [OverlayEntry] for the given tutorial step.
/// Caller is responsible for removing any previous overlay and inserting this one.
OverlayEntry createTutorialOverlayEntry({
  required BuildContext context,
  required int step,
  required TutorialStepConfig config,
  required VoidCallback onRemove,
  required void Function(int newStep) onStepChanged,
}) {
  final overlayContext = context;
  final l10n = AppLocalizations.of(overlayContext)!;
  final messages = config.messages;
  final keys = config.keys;
  const defaultInflate = 8.0;
  double inflateForStep(int stepIndex) {
    if (config.inflates == null || stepIndex >= config.inflates!.length) {
      return defaultInflate;
    }
    return config.inflates![stepIndex];
  }

  if (messages.isEmpty) {
    return OverlayEntry(builder: (_) => const SizedBox.shrink());
  }
  final stepClamped = step.clamp(0, messages.length - 1);
  final hasIntro = config.hasIntro;
  final isIntroStep = hasIntro && stepClamped == 0;
  final highlightIndex = hasIntro ? stepClamped - 1 : stepClamped;
  final key = isIntroStep || highlightIndex < 0 || highlightIndex >= keys.length
      ? null
      : keys[highlightIndex];
  final message = messages[stepClamped];
  final inflateAmount =
      isIntroStep ? defaultInflate : inflateForStep(highlightIndex);
  final isLast = stepClamped == messages.length - 1;

  return OverlayEntry(
    builder: (ctx) {
      Rect? highlightRect;
      double? tooltipTop;
      double? tooltipBottom;
      double? tooltipLeft;
      double? tooltipRight;
      final overlayBox =
          Overlay.of(ctx).context.findRenderObject() as RenderBox?;
      // Copy width/height so we never pass another RenderBox's Size into layout.
      final size = overlayBox != null && overlayBox.hasSize
          ? Size(overlayBox.size.width, overlayBox.size.height)
          : MediaQuery.sizeOf(ctx);

      if (isIntroStep) {
        tooltipTop = 48.0;
        tooltipLeft = 24.0;
        tooltipRight = 24.0; // full-width tooltip for intro
      } else {
        final targetRect = _targetRectInOverlay(key, overlayBox);
        highlightRect = targetRect != null
            ? (inflateAmount > 0
                ? targetRect.inflate(inflateAmount)
                : targetRect)
            : null;
        final effectiveHighlightRect =
            highlightRect ?? Rect.fromLTWH(24, 100, size.width - 48, 120);
        if (highlightRect != null) {
          const topMargin = 16.0;
          const bottomMargin = 24.0;
          const maxTooltipHeight = 320.0;
          final rect = effectiveHighlightRect;
          final bottomLimit = size.height - bottomMargin;
          final preferredBelow = rect.bottom + 12;
          if (preferredBelow + maxTooltipHeight <= bottomLimit) {
            tooltipTop =
                preferredBelow.clamp(topMargin, bottomLimit - maxTooltipHeight);
          } else if (rect.top - 12 - maxTooltipHeight >= topMargin) {
            tooltipBottom = size.height - (rect.top - 12);
          } else {
            tooltipTop = (rect.bottom - maxTooltipHeight)
                .clamp(topMargin, bottomLimit - maxTooltipHeight);
          }
          tooltipLeft =
              effectiveHighlightRect.left.clamp(16.0, size.width - 280);
        } else {
          tooltipTop = 48.0;
          tooltipLeft = 24.0;
          tooltipRight = 24.0;
        }
      }

      final introParts = isIntroStep && message.contains('\n\n')
          ? message.split('\n\n')
          : null;

      return SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (isLast) {
                    onRemove();
                  } else {
                    onStepChanged(stepClamped + 1);
                  }
                },
              ),
            ),
            if (!isIntroStep && highlightRect != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: TutorialBarrierPainter(
                      barrierColor: Theme.of(ctx)
                          .colorScheme
                          .scrim
                          .withValues(alpha: 0.5),
                      highlightRect: highlightRect,
                      highlightRadius: 8,
                    ),
                  ),
                ),
              ),
            if (isIntroStep)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    color:
                        Theme.of(ctx).colorScheme.scrim.withValues(alpha: 0.5),
                  ),
                ),
              ),
            if (isIntroStep || tooltipTop != null || tooltipBottom != null)
              Positioned(
                left: tooltipLeft,
                top: tooltipBottom == null ? tooltipTop : null,
                bottom: tooltipBottom,
                right: tooltipRight,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: tooltipRight != null ? size.width - 48 : 280,
                  ),
                  child: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(12),
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (introParts != null && introParts.length >= 2) ...[
                            Text(
                              introParts[0],
                              style:
                                  Theme.of(ctx).textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              introParts.sublist(1).join('\n\n'),
                              style: Theme.of(ctx).textTheme.bodyMedium,
                            ),
                          ] else
                            Text(
                              message,
                              style: Theme.of(ctx).textTheme.bodyMedium,
                            ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (stepClamped > 0)
                                TextButton(
                                  onPressed: () {
                                    onStepChanged(stepClamped - 1);
                                  },
                                  child: Text(l10n.commonTutorialPrevious),
                                ),
                              if (stepClamped > 0) const SizedBox(width: 8),
                              TextButton(
                                onPressed: () {
                                  if (isLast) {
                                    onRemove();
                                  } else {
                                    onStepChanged(stepClamped + 1);
                                  }
                                },
                                child: Text(isLast
                                    ? l10n.commonTutorialDone
                                    : l10n.commonTutorialNext),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Converts a target widget's global rect into the overlay's local space.
///
/// Tutorials are often inserted into a nested [Overlay] (for example
/// [AppSnackbarHost] below an app bar). Global/screen coordinates would paint
/// the cut-out consistently too low.
Rect? _targetRectInOverlay(GlobalKey? key, RenderBox? overlayBox) {
  final box = key?.currentContext?.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return null;
  final origin = overlayBox != null && overlayBox.hasSize
      ? overlayBox.localToGlobal(Offset.zero)
      : Offset.zero;
  return (box.localToGlobal(Offset.zero) - origin) & box.size;
}

/// Shared barrier painter for tutorial overlays (scrim with cut-out highlight).
class TutorialBarrierPainter extends CustomPainter {
  final Color barrierColor;
  final Rect highlightRect;
  final double highlightRadius;

  TutorialBarrierPainter({
    required this.barrierColor,
    required this.highlightRect,
    required this.highlightRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final highlightPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
            highlightRect, Radius.circular(highlightRadius)),
      );
    final path =
        Path.combine(PathOperation.difference, fullPath, highlightPath);
    canvas.drawPath(path, Paint()..color = barrierColor);
  }

  @override
  bool shouldRepaint(covariant TutorialBarrierPainter oldDelegate) =>
      oldDelegate.highlightRect != highlightRect ||
      oldDelegate.barrierColor != barrierColor;
}
