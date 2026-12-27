import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart' show TurnableCard;

/// A small card of a Cards grid (a symbol, a word, a rule): a sideways drag turns it between
/// [front] and [back], a tap opens it ([onTap]: the full cards, at this one). As thick as a full
/// card ([TurnableCard]'s own thickness). It fills its cell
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
  });

  final Widget front;
  final Widget back;
  final VoidCallback? onTap;
  final Object? identity;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => TurnableCard(
        resetIdentity: identity,
        borderRadius: radius,
        outerPadding: EdgeInsets.zero,
        fixedFaceHeight: constraints.maxHeight,
        // In its place while it turns: the full cards may open over it meanwhile.
        liftWhileTurning: false,
        // One drag across the grid turns every card it touches.
        sharesDrag: true,
        decoration: (context, angle) => BoxDecoration(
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

/// Where the small cards of a Cards grid are, by what each shows ([T]: a concept's id, a symbol's
/// key, a step's id): the full cards open out of them and close back into them
/// ([CardStackView.tileRectOf], [CardStackView.onReveal]). A grid wraps each small card in
/// [anchor].
class CardGridAnchors<T extends Object> {
  final _keys = <T, GlobalKey>{};

  /// [tile], findable as [id]'s small card.
  Widget anchor(T id, Widget tile) =>
      KeyedSubtree(key: _keys.putIfAbsent(id, () => GlobalKey(debugLabel: 'card-tile-$id')), child: tile);

  RenderBox? _box(T? id) {
    final box = id == null ? null : _keys[id]?.currentContext?.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize ? box : null;
  }

  /// Where [id]'s small card is on screen; null when the grid does not have it built.
  Rect? rectOf(T? id) {
    final box = _box(id);
    return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  }

  /// Scrolls the grid, at once, so [id]'s small card is on screen. One the grid has not built
  /// is reached by its row, from the small cards that are built: [order] is the grid's cards in
  /// order, in rows as high as each other (without it the grid stays where it is).
  void reveal(T id, {List<T>? order, double spacing = CardTileRow.defaultSpacing}) {
    final context = _keys[id]?.currentContext;
    if (context != null && _box(id) != null) {
      unawaited(Scrollable.ensureVisible(context, alignment: 0.3));
      return;
    }
    final target = order?.indexOf(id) ?? -1;
    if (order == null || target < 0) return;
    // The built small cards, by the row they stand on: the fullest row says how many go across.
    final rows = <double, List<int>>{};
    for (final (index, other) in order.indexed) {
      final box = _box(other);
      if (box != null) rows.putIfAbsent(box.localToGlobal(Offset.zero).dy.roundToDouble(), () => []).add(index);
    }
    if (rows.isEmpty) return;
    final columns = rows.values.map((row) => row.length).reduce(math.max);
    final built = rows.values.first.first;
    final builtContext = _keys[order[built]]?.currentContext;
    final position = builtContext == null ? null : Scrollable.maybeOf(builtContext)?.position;
    final box = _box(order[built]);
    if (position == null || box == null) return;
    final offset = position.pixels + (target ~/ columns - built ~/ columns) * (box.size.height + spacing);
    position.jumpTo(offset.clamp(position.minScrollExtent, position.maxScrollExtent));
  }
}
