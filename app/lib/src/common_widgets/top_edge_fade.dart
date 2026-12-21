import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;

/// Where Apple's glass bar floats at the bottom (iOS 26), the top bar has no band of its own: it
/// is the page's colour, and the content fades into it at its edge, as iOS's soft scroll edge
/// effect does. Over [child]'s top [height], the page colour from full to clear; taps pass through.
class TopEdgeFade extends StatelessWidget {
  const TopEdgeFade({super.key, required this.child, this.height = 18});

  final Widget child;
  final double height;

  static const fadeKey = 'top-edge-fade';

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: height,
          // A turning card is lifted in front of the page: the fade goes with it, to stay on top.
          child: AboveTurningCards(
            child: IgnorePointer(
              key: const ValueKey<String>(fadeKey),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [page, page.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A round glass-like bubble behind a top-bar button on iOS 26, as Apple's bar buttons sit in
/// glass there: translucent surface, a hairline edge and a soft shadow.
class TopBarBubble extends StatelessWidget {
  const TopBarBubble({super.key, required this.child, this.size = 38});

  final Widget child;
  final double size;

  static const bubbleKey = 'top-bar-bubble';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Container(
        key: const ValueKey<String>(bubbleKey),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark ? Colors.white.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.75),
          border: Border.all(color: scheme.onSurface.withValues(alpha: dark ? 0.14 : 0.06), width: 0.5),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.3 : 0.08), blurRadius: 8, offset: const Offset(0, 2)),
          ],
        ),
        child: Center(child: child),
      ),
    );
  }
}
