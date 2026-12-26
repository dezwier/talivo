import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart' show TurnableCard;

/// A small card of a Cards grid (a symbol, a word, a rule): a sideways drag turns it between
/// [front] and [back], a tap opens it ([onTap]: the full cards, at this one). It fills its cell
/// (a [CardTileRow]'s). When [identity] changes (another card, another view) it shows its front
/// again.
class CardTile extends StatelessWidget {
  const CardTile({
    super.key,
    required this.front,
    required this.back,
    required this.onTap,
    this.identity,
    this.radius = 12,
    this.flat = false,
  });

  final Widget front;
  final Widget back;
  final VoidCallback? onTap;
  final Object? identity;
  final double radius;

  /// No surface or shadow of its own: the faces draw their box (a symbol's tile).
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => TurnableCard(
        resetIdentity: identity,
        borderRadius: radius,
        outerPadding: EdgeInsets.zero,
        fixedFaceHeight: constraints.maxHeight,
        thickness: flat ? 0 : 2,
        // In its place while it turns: the full cards may open over it meanwhile.
        liftWhileTurning: false,
        // One drag across the grid turns every card it touches.
        sharesDrag: true,
        decoration: (context, angle) => flat
            ? const BoxDecoration()
            : BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(radius),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 8, offset: const Offset(0, 2)),
                ],
              ),
        front: front,
        back: back,
        onTap: onTap,
      ),
    );
  }
}

/// One row of a Cards grid: [columns] cells as wide as each other, [height] high, [children] in
/// the first ones (a last row with fewer ends before the right edge).
class CardTileRow extends StatelessWidget {
  const CardTileRow({
    super.key,
    required this.columns,
    required this.height,
    required this.children,
    this.spacing = defaultSpacing,
  });

  final int columns;
  final double height;
  final List<Widget> children;
  final double spacing;

  /// Between the cells of a row, and between rows.
  static const defaultSpacing = 10.0;

  /// Small cards across [width]: three on a phone, more on a wider screen.
  static int columnsFor(double width) => math.max(3, (width / 190).floor());

  /// A cell's width in a row [width] wide.
  static double cellWidth(double width, int columns, {double spacing = defaultSpacing}) =>
      math.max(1, (width - spacing * (columns - 1)) / columns);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            Expanded(child: i < children.length ? children[i] : const SizedBox.shrink()),
          ],
        ],
      ),
    );
  }
}
