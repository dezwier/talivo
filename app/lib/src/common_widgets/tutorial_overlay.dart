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
    builder: (ctx) => _TutorialOverlayPanel(
      l10n: l10n,
      isIntroStep: isIntroStep,
      targetKey: key,
      message: message,
      inflateAmount: inflateAmount,
      isLast: isLast,
      stepClamped: stepClamped,
      onRemove: onRemove,
      onStepChanged: onStepChanged,
    ),
  );
}

/// Keeps the cut-out on [targetKey] while ancestor scrollables animate.
///
/// Overlay entries do not rebuild when a highlighted widget moves, so without
/// this the hole stays where the target was when the step opened and jumps
/// when auto-scroll finishes.
class _TutorialOverlayPanel extends StatefulWidget {
  const _TutorialOverlayPanel({
    required this.l10n,
    required this.isIntroStep,
    required this.targetKey,
    required this.message,
    required this.inflateAmount,
    required this.isLast,
    required this.stepClamped,
    required this.onRemove,
    required this.onStepChanged,
  });

  final AppLocalizations l10n;
  final bool isIntroStep;
  final GlobalKey? targetKey;
  final String message;
  final double inflateAmount;
  final bool isLast;
  final int stepClamped;
  final VoidCallback onRemove;
  final void Function(int newStep) onStepChanged;

  @override
  State<_TutorialOverlayPanel> createState() => _TutorialOverlayPanelState();
}

class _TutorialOverlayPanelState extends State<_TutorialOverlayPanel> {
  final List<ScrollPosition> _positions = [];

  @override
  void initState() {
    super.initState();
    _syncScrollSubscriptions();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncScrollSubscriptions();
    });
  }

  @override
  void didUpdateWidget(covariant _TutorialOverlayPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targetKey != widget.targetKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncScrollSubscriptions();
      });
    }
  }

  @override
  void dispose() {
    _unbindScrollables();
    super.dispose();
  }

  void _onScroll() {
    if (mounted) setState(() {});
  }

  void _unbindScrollables() {
    for (final position in _positions) {
      position.removeListener(_onScroll);
    }
    _positions.clear();
  }

  void _syncScrollSubscriptions() {
    final next = <ScrollPosition>[];
    var context = widget.targetKey?.currentContext;
    while (context != null) {
      final scrollable = context.findAncestorStateOfType<ScrollableState>();
      if (scrollable == null) break;
      next.add(scrollable.position);
      context = scrollable.context.findAncestorStateOfType<ScrollableState>()
          ?.context;
    }
    if (next.length == _positions.length) {
      var same = true;
      for (var i = 0; i < next.length; i++) {
        if (!identical(next[i], _positions[i])) {
          same = false;
          break;
        }
      }
      if (same) return;
    }
    _unbindScrollables();
    for (final position in next) {
      position.addListener(_onScroll);
    }
    _positions.addAll(next);
  }

  @override
  Widget build(BuildContext context) {
    _syncScrollSubscriptions();

    Rect? highlightRect;
    double? tooltipTop;
    double? tooltipBottom;
    double? tooltipLeft;
    double? tooltipRight;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    // Copy width/height so we never pass another RenderBox's Size into layout.
    final size = overlayBox != null && overlayBox.hasSize
        ? Size(overlayBox.size.width, overlayBox.size.height)
        : MediaQuery.sizeOf(context);

    if (widget.isIntroStep) {
      tooltipTop = 48.0;
      tooltipLeft = 24.0;
      tooltipRight = 24.0; // full-width tooltip for intro
    } else {
      final targetRect = _targetRectInOverlay(widget.targetKey, overlayBox);
      highlightRect = targetRect != null
          ? (widget.inflateAmount > 0
              ? targetRect.inflate(widget.inflateAmount)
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
        tooltipLeft = effectiveHighlightRect.left.clamp(16.0, size.width - 296);
      } else {
        tooltipTop = 48.0;
        tooltipLeft = 24.0;
        tooltipRight = 24.0;
      }
    }

    // A message with a blank line: its first paragraph is the step's title.
    final introParts = widget.message.contains('\n\n')
        ? widget.message.split('\n\n')
        : null;
    final l10n = widget.l10n;
    final isLast = widget.isLast;
    final stepClamped = widget.stepClamped;

    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (isLast) {
                  widget.onRemove();
                } else {
                  widget.onStepChanged(stepClamped + 1);
                }
              },
            ),
          ),
          if (!widget.isIntroStep && widget.targetKey != null)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: TutorialBarrierPainter(
                    barrierColor: Theme.of(context)
                        .colorScheme
                        .scrim
                        .withValues(alpha: 0.5),
                    targetKey: widget.targetKey,
                    overlayBox: overlayBox,
                    inflateAmount: widget.inflateAmount,
                    highlightRadius: 8,
                  ),
                ),
              ),
            ),
          if (widget.isIntroStep)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  color:
                      Theme.of(context).colorScheme.scrim.withValues(alpha: 0.5),
                ),
              ),
            ),
          if (widget.isIntroStep || tooltipTop != null || tooltipBottom != null)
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
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (introParts != null && introParts.length >= 2) ...[
                          Text(
                            introParts[0],
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            introParts.sublist(1).join('\n\n'),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ] else
                          Text(
                            widget.message,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (stepClamped > 0)
                              TextButton(
                                onPressed: () {
                                  widget.onStepChanged(stepClamped - 1);
                                },
                                child: Text(l10n.commonTutorialPrevious),
                              ),
                            if (stepClamped > 0) const SizedBox(width: 8),
                            TextButton(
                              onPressed: () {
                                if (isLast) {
                                  widget.onRemove();
                                } else {
                                  widget.onStepChanged(stepClamped + 1);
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
  }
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
///
/// The cut-out is resolved in [paint] so it uses the target's post-layout
/// position. Measuring during build would lag one frame behind auto-scroll.
class TutorialBarrierPainter extends CustomPainter {
  TutorialBarrierPainter({
    required this.barrierColor,
    required this.targetKey,
    required this.overlayBox,
    required this.inflateAmount,
    required this.highlightRadius,
  });

  final Color barrierColor;
  final GlobalKey? targetKey;
  final RenderBox? overlayBox;
  final double inflateAmount;
  final double highlightRadius;

  /// Last painted cut-out, exposed for tests.
  Rect? highlightRect;

  @override
  void paint(Canvas canvas, Size size) {
    final targetRect = _targetRectInOverlay(targetKey, overlayBox);
    if (targetRect == null) return;
    highlightRect = inflateAmount > 0
        ? targetRect.inflate(inflateAmount)
        : targetRect;
    final fullPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final highlightPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
            highlightRect!, Radius.circular(highlightRadius)),
      );
    final path =
        Path.combine(PathOperation.difference, fullPath, highlightPath);
    canvas.drawPath(path, Paint()..color = barrierColor);
  }

  @override
  bool shouldRepaint(covariant TutorialBarrierPainter oldDelegate) => true;
}
