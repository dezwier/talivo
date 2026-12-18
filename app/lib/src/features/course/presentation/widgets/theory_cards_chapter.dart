import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_deck.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_cards_chapter_header.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_deck_tile.dart';

/// A chapter of the theory Cards tab: its heading, and under it its cards' grid, which opens and
/// folds smoothly ([open]): the room grows and the cards fade in once it is there; folding, they
/// fade out first. A folded chapter builds no tiles.
class TheoryCardsChapter extends StatefulWidget {
  const TheoryCardsChapter({
    super.key,
    required this.group,
    required this.open,
    required this.onToggle,
    required this.tile,
  });

  final TheoryDeckGroup group;
  final bool open;
  final VoidCallback onToggle;

  /// A card's tile.
  final Widget Function(CourseStep step) tile;

  static const duration = Duration(milliseconds: 340);

  /// The grid's metrics (as the loading grid's).
  static const maxTileWidth = 240.0;
  static const spacing = 12.0;
  static const padding = EdgeInsets.fromLTRB(16, 0, 16, 12);

  /// Tiles per row across [width] (as a SliverGridDelegateWithMaxCrossAxisExtent of [maxTileWidth]).
  static int columns(double width) => math.max(1, ((width - padding.horizontal) / (maxTileWidth + spacing)).ceil());

  @override
  State<TheoryCardsChapter> createState() => _TheoryCardsChapterState();
}

class _TheoryCardsChapterState extends State<TheoryCardsChapter> with SingleTickerProviderStateMixin {
  late final AnimationController _open =
      AnimationController(vsync: this, duration: TheoryCardsChapter.duration, value: widget.open ? 1 : 0);

  // The room eases in and out; the cards come in over its last part and leave over its first.
  late final Animation<double> _size = CurvedAnimation(parent: _open, curve: Curves.easeInOutCubic);
  late final Animation<double> _fade = CurvedAnimation(
    parent: _open,
    curve: const Interval(0.35, 1, curve: Curves.easeOut),
    reverseCurve: const Interval(0.45, 1, curve: Curves.easeIn),
  );

  @override
  void didUpdateWidget(covariant TheoryCardsChapter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != oldWidget.open) widget.open ? _open.forward() : _open.reverse();
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TheoryCardsChapterHeader(group: widget.group, open: widget.open, onTap: widget.onToggle),
        AnimatedBuilder(
          animation: _open,
          builder: (context, grid) => _open.isDismissed
              ? const SizedBox.shrink()
              : ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: _size.value,
                    child: FadeTransition(opacity: _fade, child: grid),
                  ),
                ),
          child: _Grid(cards: widget.group.cards, tile: widget.tile),
        ),
      ],
    );
  }
}

/// The chapter's tiles, rows of [TheoryCardsChapter.columns] at [TheoryDeckTile.height].
class _Grid extends StatelessWidget {
  const _Grid({required this.cards, required this.tile});

  final List<CourseStep> cards;
  final Widget Function(CourseStep step) tile;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = TheoryCardsChapter.columns(constraints.maxWidth);
        return Padding(
          padding: TheoryCardsChapter.padding,
          child: Column(
            children: [
              for (var start = 0; start < cards.length; start += columns) ...[
                if (start > 0) const SizedBox(height: TheoryCardsChapter.spacing),
                SizedBox(
                  height: TheoryDeckTile.height,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = start; i < start + columns; i++) ...[
                        if (i > start) const SizedBox(width: TheoryCardsChapter.spacing),
                        Expanded(child: i < cards.length ? tile(cards[i]) : const SizedBox.shrink()),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
