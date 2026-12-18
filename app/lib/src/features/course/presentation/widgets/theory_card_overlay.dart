import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/clear_of_bottom_bar.dart';

/// A card opened over the screen it was tapped on: the screen stays, dimmed a lot, and the card
/// ([child], a TheoryCardPreview) sits in the middle, clear of the status bar and of Apple's
/// floating tab bar. A tap on the dimmed screen, or Back, closes it ([onClose]). The card grows
/// in a little as it opens.
class TheoryCardOverlay extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onClose();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            button: true,
            label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
            child: GestureDetector(
              key: const ValueKey<String>(barrierKey),
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: ColoredBox(color: Colors.black.withValues(alpha: dim)),
            ),
          ),
          ClearOfBottomBar(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = math.min(constraints.maxWidth, maxWidth);
                    // The card is 32 narrower than its box (the turn's room at its sides).
                    final height = math.min(constraints.maxHeight, (width - 32) * aspect);
                    return Center(
                      child: SizedBox(
                        width: width,
                        height: height,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.94, end: 1),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          builder: (context, scale, card) => Transform.scale(scale: scale, child: card),
                          child: MediaQuery.removePadding(
                            context: context,
                            removeTop: true,
                            removeBottom: true,
                            child: child,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
