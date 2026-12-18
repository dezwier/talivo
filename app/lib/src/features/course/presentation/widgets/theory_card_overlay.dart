import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/clear_of_bottom_bar.dart';

/// A card opened over the screen it was tapped on: the screen stays, dimmed a lot, and the card
/// ([child], a TheoryCardPreview) sits in the middle, clear of the status bar and of Apple's
/// floating tab bar. A tap on the dimmed screen, Back, or sliding the card up or down closes it
/// ([onClose]). The card grows in a little as it opens.
///
/// Sliding: a vertical drag anywhere moves the card, the dim lightening as it goes; past
/// [dismissDistance] (or flung) it slides off that way and closes, else it springs back. A side of
/// the card that scrolls scrolls first; pulled past its top or bottom, it moves the card.
class TheoryCardOverlay extends StatefulWidget {
  const TheoryCardOverlay({super.key, required this.onClose, required this.child});

  final VoidCallback onClose;
  final Widget child;

  static const barrierKey = 'theory-card-overlay-barrier';

  /// How dark the screen goes behind the card.
  static const dim = 0.78;

  /// The widest the card's box gets (a tablet), its card 32 narrower.
  static const maxWidth = 520.0;

  /// The card's height for its width, at most the room there is.
  static const aspect = 1.5;

  /// How far the card is slid before letting go closes it.
  static const dismissDistance = 110.0;

  /// A fling at least this fast (logical px/s) closes it whatever the distance.
  static const dismissVelocity = 700.0;

  @override
  State<TheoryCardOverlay> createState() => _TheoryCardOverlayState();
}

class _TheoryCardOverlayState extends State<TheoryCardOverlay> with SingleTickerProviderStateMixin {
  /// The card's slide, down positive.
  late final AnimationController _slide = AnimationController.unbounded(vsync: this);
  bool _closing = false;

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    widget.onClose();
  }

  void _dragBy(double dy) {
    if (_closing) return;
    _slide.stop();
    _slide.value += dy;
  }

  /// Let go: off the screen and closed, or back to the middle.
  void _release(double velocity) {
    if (_closing) return;
    final offset = _slide.value;
    final flung = velocity.abs() >= TheoryCardOverlay.dismissVelocity;
    final far = offset.abs() >= TheoryCardOverlay.dismissDistance;
    if (!flung && !far) {
      _slide.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutBack);
      return;
    }
    final down = flung ? velocity > 0 : offset > 0;
    final away = MediaQuery.sizeOf(context).height;
    // It goes on sliding while the screen fades it out.
    _slide.animateTo(down ? away : -away, duration: const Duration(milliseconds: 260), curve: Curves.easeIn);
    _close();
  }

  /// A scrolling side of the card pulled past its end moves the card; letting go settles it.
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is OverscrollNotification && n.dragDetails != null) {
      _dragBy(-n.overscroll);
    } else if (n is ScrollUpdateNotification && n.dragDetails != null && _slide.value != 0) {
      // Pulled back the other way: the card returns first (the side scrolled a little; fine).
      final dy = -(n.scrollDelta ?? 0);
      if ((_slide.value > 0 && dy < 0) || (_slide.value < 0 && dy > 0)) _dragBy(dy);
    } else if (n is ScrollEndNotification && _slide.value != 0) {
      // The finger's speed, down positive, as the card's slide.
      _release(n.dragDetails?.primaryVelocity ?? 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: GestureDetector(
        onVerticalDragUpdate: (d) => _dragBy(d.primaryDelta ?? 0),
        onVerticalDragEnd: (d) => _release(d.primaryVelocity ?? 0),
        onVerticalDragCancel: () => _release(0),
        child: AnimatedBuilder(
          animation: _slide,
          builder: (context, card) {
            final offset = _slide.value;
            final away = (offset.abs() / 400).clamp(0.0, 1.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                Semantics(
                  button: true,
                  label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
                  child: GestureDetector(
                    key: const ValueKey<String>(TheoryCardOverlay.barrierKey),
                    behavior: HitTestBehavior.opaque,
                    onTap: _close,
                    child: ColoredBox(color: Colors.black.withValues(alpha: TheoryCardOverlay.dim * (1 - 0.6 * away))),
                  ),
                ),
                Transform.translate(offset: Offset(0, offset), child: card),
              ],
            );
          },
          child: ClearOfBottomBar(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = math.min(constraints.maxWidth, TheoryCardOverlay.maxWidth);
                    // The card is 32 narrower than its box (the turn's room at its sides).
                    final height = math.min(constraints.maxHeight, (width - 32) * TheoryCardOverlay.aspect);
                    return Center(
                      child: SizedBox(
                        width: width,
                        height: height,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.94, end: 1),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          builder: (context, scale, card) => Transform.scale(scale: scale, child: card),
                          child: NotificationListener<ScrollNotification>(
                            onNotification: _onScroll,
                            child: MediaQuery.removePadding(
                              context: context,
                              removeTop: true,
                              removeBottom: true,
                              child: widget.child,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
