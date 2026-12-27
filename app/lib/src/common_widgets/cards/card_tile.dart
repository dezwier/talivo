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

/// A grid's small cards as its full cards see them ([CardStackView.tiles]), by the index both
/// know a card by: where one is on screen ([rectOf], global; null when the grid has not built
/// it), bringing one on screen ([reveal]), hiding the one that is becoming its full card
/// ([hide]; null: none), and a small card's face to draw on the way ([build], in a box as large
/// as the small card). [radius] is a small card's corners.
class CardStackTiles {
  const CardStackTiles({
    required this.rectOf,
    required this.reveal,
    required this.hide,
    required this.build,
    this.radius = 12,
  });

  final Rect? Function(int index) rectOf;
  final void Function(int index) reveal;
  final void Function(int? index) hide;
  final Widget Function(BuildContext context, int index) build;
  final double radius;
}

/// Where the small cards of a Cards grid are, by what each shows ([T]: a concept's id, a symbol's
/// key, a step's id). A grid wraps each small card in [anchor] and hands its full cards
/// [tiles].
class CardGridAnchors<T extends Object> {
  final _keys = <T, GlobalKey>{};

  /// The small card that is becoming its full card: not drawn in the grid meanwhile.
  final ValueNotifier<T?> _hidden = ValueNotifier<T?>(null);

  /// [tile], findable as [id]'s small card.
  Widget anchor(T id, Widget tile) => KeyedSubtree(
        key: _keys.putIfAbsent(id, () => GlobalKey(debugLabel: 'card-tile-$id')),
        child: ValueListenableBuilder<T?>(
          valueListenable: _hidden,
          child: tile,
          builder: (context, hidden, tile) => Visibility(
            visible: hidden != id,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: tile!,
          ),
        ),
      );

  /// The grid's small cards for its full cards: [order] is what the cards show, in the full
  /// cards' order, and [build] the small card of one. [rows] false: the rows are not as high as
  /// each other, so a small card the grid has not built is not brought on screen.
  CardStackTiles tiles(
    List<T> order, {
    required Widget Function(BuildContext context, T id) build,
    bool rows = true,
    double radius = 12,
    double spacing = CardTileRow.defaultSpacing,
  }) {
    T? at(int? index) => index != null && index >= 0 && index < order.length ? order[index] : null;
    return CardStackTiles(
      rectOf: (index) => rectOf(at(index)),
      reveal: (index) {
        final id = at(index);
        if (id != null) reveal(id, order: rows ? order : null, spacing: spacing);
      },
      hide: (index) => _hidden.value = at(index),
      build: (context, index) {
        final id = at(index);
        return id == null ? const SizedBox.shrink() : build(context, id);
      },
      radius: radius,
    );
  }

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
