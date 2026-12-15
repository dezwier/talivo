import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/tutorial_step_card.dart';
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
      stepCount: messages.length,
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
    required this.stepCount,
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
  final int stepCount;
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
      context = scrollable.context
          .findAncestorStateOfType<ScrollableState>()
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

    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    // Copy width/height so we never pass another RenderBox's Size into layout.
    final size = overlayBox != null && overlayBox.hasSize
        ? Size(overlayBox.size.width, overlayBox.size.height)
        : MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);

    // A message with a blank line: its first paragraph is the step's title.
    final parts = widget.message.split('\n\n');
    final title = parts.length >= 2 ? parts.first : null;
    final body =
        parts.length >= 2 ? parts.skip(1).join('\n\n') : widget.message;
    final l10n = widget.l10n;
    final isLast = widget.isLast;
    final stepClamped = widget.stepClamped;
    void next() =>
        isLast ? widget.onRemove() : widget.onStepChanged(stepClamped + 1);

    final targetRect = widget.isIntroStep
        ? null
        : _targetRectInOverlay(widget.targetKey, overlayBox);
    final highlightRect = targetRect == null || widget.inflateAmount <= 0
        ? targetRect
        : targetRect.inflate(widget.inflateAmount);

    final cardWidth = (size.width - 2 * _cardSideMargin).clamp(0.0, 400.0);
    final cardLeft = highlightRect == null
        ? (size.width - cardWidth) / 2
        : (highlightRect.center.dx - cardWidth / 2).clamp(
            _cardSideMargin,
            (size.width - _cardSideMargin - cardWidth)
                .clamp(_cardSideMargin, double.infinity),
          );

    double? cardTop;
    double? cardBottom;
    var pointer = TutorialCardPointer.none;
    if (highlightRect != null) {
      final topLimit = padding.top + 12;
      final bottomLimit = size.height - padding.bottom - 12;
      if (highlightRect.bottom + _cardGap + _estimatedCardHeight <=
          bottomLimit) {
        cardTop = highlightRect.bottom + _cardGap;
        pointer = TutorialCardPointer.up;
      } else if (highlightRect.top - _cardGap - _estimatedCardHeight >=
          topLimit) {
        cardBottom = size.height - (highlightRect.top - _cardGap);
        pointer = TutorialCardPointer.down;
      } else {
        cardTop = (highlightRect.bottom - _estimatedCardHeight)
            .clamp(topLimit, bottomLimit - _estimatedCardHeight);
      }
    }

    final card = TutorialStepCard(
      // A new card per step, so each one fades in.
      key: ValueKey<int>(stepClamped),
      title: title,
      body: body,
      stepIndex: stepClamped,
      stepCount: widget.stepCount,
      nextLabel: isLast ? l10n.commonTutorialDone : l10n.commonTutorialNext,
      previousLabel: l10n.commonTutorialPrevious,
      isLast: isLast,
      onNext: next,
      onPrevious:
          stepClamped > 0 ? () => widget.onStepChanged(stepClamped - 1) : null,
      pointer: pointer,
      pointerX:
          highlightRect == null ? null : highlightRect.center.dx - cardLeft,
    );
    final scrimColor =
        Theme.of(context).colorScheme.scrim.withValues(alpha: 0.55);

    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: next,
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: highlightRect != null
                  ? CustomPaint(
                      painter: TutorialBarrierPainter(
                        barrierColor: scrimColor,
                        targetKey: widget.targetKey,
                        overlayBox: overlayBox,
                        inflateAmount: widget.inflateAmount,
                        highlightRadius: 14,
                      ),
                    )
                  : ColoredBox(color: scrimColor),
            ),
          ),
          if (highlightRect == null)
            Positioned.fill(
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _cardSideMargin,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: SingleChildScrollView(child: card),
                    ),
                  ),
                ),
              ),
            )
          else
            Positioned(
              left: cardLeft,
              width: cardWidth,
              top: cardTop,
              bottom: cardBottom,
              child: card,
            ),
        ],
      ),
    );
  }
}

/// Space between the card and the screen's sides.
const double _cardSideMargin = 16;

/// Space between the highlighted target and the card's notch.
const double _cardGap = 4;

/// Room a card needs, to choose between below and above its target.
const double _estimatedCardHeight = 300;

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
    highlightRect =
        inflateAmount > 0 ? targetRect.inflate(inflateAmount) : targetRect;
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
