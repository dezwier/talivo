import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/common_widgets/floating_round_button.dart';
import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';

/// The full cards of a Cards grid, opened over it at the card that was tapped ([initialIndex]):
/// one full-width card under the other, scrolling on to the next ones and back to the ones
/// before. The view button floats over them as over the grid, with a button that closes them;
/// Back and a swipe from the left edge close them too ([onClose]). The last child of the
/// screen's Stack.
///
/// The grid and the full cards are two views of the same cards ([tiles]: the grid's small
/// cards). The tapped small card itself becomes its full card: one rounded shape travels from
/// the small card's place to the full card's, on a slight arc, the small card's face stretching
/// with it and giving way to the full card's inside; meanwhile the grid dims away and the other
/// full cards rise in. Closing takes the card in view back into its small card the same way
/// (the grid first brings that one on screen). Without [tiles], or for a small card the grid
/// does not have, the cards fade.
///
/// A card is built by [itemBuilder] as it comes into view. A card without a height of its own (a
/// symbol's, a rule's) goes in a [CardStackItem].
class CardStackView extends StatefulWidget {
  const CardStackView({
    super.key,
    required this.itemCount,
    required this.initialIndex,
    required this.itemBuilder,
    required this.onClose,
    this.onNearEnd,
    this.tiles,
    this.viewButton = const CardsViewButton(),
  });

  /// The screen's view button, floating over the full cards as over its grid.
  final Widget viewButton;

  final int itemCount;
  final int initialIndex;
  final IndexedWidgetBuilder itemBuilder;
  final VoidCallback onClose;

  /// The last cards are in view: more may be loaded.
  final VoidCallback? onNearEnd;

  /// The grid's small cards, which the full cards open out of and close into.
  final CardStackTiles? tiles;

  static const viewKey = 'card-stack-view';
  static const closeKey = 'card-stack-close';

  /// The small card's face, while it becomes its full card.
  static const morphTileKey = 'card-stack-morph-tile';

  /// How long a small card takes to become its full card, and back.
  static const openDuration = Duration(milliseconds: 440);
  static const closeDuration = Duration(milliseconds: 360);

  /// A full card's corners.
  static const cardRadius = 16.0;

  @override
  State<CardStackView> createState() => _CardStackViewState();
}

class _CardStackViewState extends State<CardStackView> with SingleTickerProviderStateMixin {
  final _center = GlobalKey();
  final _view = GlobalKey();
  late final int _first = widget.initialIndex.clamp(0, math.max(0, widget.itemCount - 1));
  late final AnimationController _shown = AnimationController(
    vsync: this,
    duration: CardStackView.openDuration,
    reverseDuration: CardStackView.closeDuration,
  );

  /// The shape's way: slow out of its small card, fast across, slow into place.
  late final Animation<double> _travel = CurvedAnimation(parent: _shown, curve: Curves.easeInOutCubic);

  Animation<double> _part(double begin, double end) =>
      CurvedAnimation(parent: _shown, curve: Interval(begin, end, curve: Curves.easeOut));

  /// The grid dims away first; the small card's face, drawn over the full card's, clears in
  /// the first half; the other cards and the buttons come once the shape is most of the way.
  late final Animation<double> _scrim = _part(0, 0.65);
  late final Animation<double> _tileFace = _part(0.08, 0.55);
  late final Animation<double> _others = _part(0.45, 1);
  late final Animation<double> _plate = _part(0.8, 1);

  /// The full cards that are built, by index: where each is, for the morph.
  final _cards = <int, GlobalKey>{};

  /// The card that morphs (the tapped one opening, the one in view closing): its list row's
  /// place, the card's own inside it, and its small card's, in this view's coordinates. Null:
  /// it fades with the others.
  late int _morphing = _first;
  Rect? _row;
  Rect? _to;
  Rect? _from;
  MaterialRectArcTween? _arc;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    // The cards are laid out once, unseen, to know where the tapped one lies.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _measure(_first));
      _shown.forward();
    });
  }

  @override
  void dispose() {
    // Its small card shows again; not now, while the tree is being taken down.
    final tiles = widget.tiles;
    if (tiles != null && _from != null) scheduleMicrotask(() => tiles.hide(null));
    _shown.dispose();
    super.dispose();
  }

  RenderBox? get _box {
    final box = _view.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  /// Reads where the card at [index] and its small card are, and hides the small card (the
  /// shape carries its face from here); without either, no morph.
  void _measure(int index) {
    _morphing = index;
    _row = _to = _from = _arc = null;
    final view = _box;
    final row = _cards[index]?.currentContext?.findRenderObject();
    final tile = widget.tiles?.rectOf(index);
    if (view == null || row is! RenderBox || !row.hasSize || tile == null) {
      widget.tiles?.hide(null);
      return;
    }
    final rowRect = row.localToGlobal(Offset.zero, ancestor: view) & row.size;
    // The card in its row: a phone's width at most, in from the edges, above the row's gutter.
    final width = math.min(rowRect.width, 520.0);
    final gutter = dictionaryCardRowPadding();
    final card = Rect.fromLTWH(
      rowRect.left + (rowRect.width - width) / 2 + kDictionaryCardHorizontalMargin,
      rowRect.top + gutter.top,
      math.max(1, width - 2 * kDictionaryCardHorizontalMargin),
      math.max(1, rowRect.height - gutter.vertical),
    );
    _row = rowRect;
    _to = card;
    _from = view.globalToLocal(tile.topLeft) & tile.size;
    _arc = MaterialRectArcTween(begin: _from, end: _to);
    widget.tiles?.hide(index);
  }

  /// Where the shape is now.
  Rect get _shape => _arc!.lerp(_travel.value);

  double get _radius => lerpDouble(widget.tiles?.radius ?? 12, CardStackView.cardRadius, _travel.value)!;

  /// The card in view: the first one that reaches under the top of the view.
  int _inView() {
    final view = _box;
    if (view == null) return _first;
    final built = _cards.keys.toList()..sort();
    for (final index in built) {
      final card = _cards[index]?.currentContext?.findRenderObject();
      if (card is! RenderBox || !card.hasSize) continue;
      final rect = card.localToGlobal(Offset.zero, ancestor: view) & card.size;
      if (rect.bottom > view.size.height * 0.2 && rect.top < view.size.height) return index;
    }
    return _first;
  }

  /// Closes: the card in view goes back into its small card, the rest fades, then [onClose].
  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    final index = _inView();
    final binding = WidgetsBinding.instance;
    final tiles = widget.tiles;
    // Twice: a small card the grid had not built is there after the first.
    for (var pass = 0; pass < 2 && tiles != null; pass++) {
      tiles.reveal(index);
      binding.scheduleFrame();
      await binding.endOfFrame;
      if (!mounted) return;
    }
    setState(() => _measure(index));
    await _shown.reverse();
    if (!mounted) return;
    tiles?.hide(null);
    _from = null;
    widget.onClose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 800) widget.onNearEnd?.call();
    return false;
  }

  bool get _morphs => _arc != null && _row != null && _to != null;

  /// The card at [index]: the morphing one drawn inside the travelling shape, any other
  /// rising in with the view.
  Widget _card(BuildContext context, int index) {
    final child = widget.itemBuilder(context, index);
    return KeyedSubtree(
      key: _cards.putIfAbsent(index, () => GlobalKey(debugLabel: 'card-stack-$index')),
      child: AnimatedBuilder(
        animation: _shown,
        child: child,
        builder: (context, child) {
          if (index != _morphing || !_morphs) {
            final shown = _others.value;
            if (shown >= 1) return child!;
            return Opacity(
              opacity: shown,
              child: Transform.translate(offset: Offset(0, 28 * (1 - shown)), child: child),
            );
          }
          if (_shown.value >= 1) return child!;
          final row = _row!, to = _to!;
          final shape = _shape;
          final scale = shape.width / to.width;
          // The card's own place in its row, which the shape's place and size stand for.
          final inRow = to.topLeft - row.topLeft;
          return Transform(
            transform: Matrix4.identity()
              // ignore: deprecated_member_use
              ..translate(shape.left - row.left - inRow.dx * scale, shape.top - row.top - inRow.dy * scale)
              // ignore: deprecated_member_use
              ..scale(scale, scale, 1.0),
            child: ClipRRect(
              clipper: _ShapeClipper(
                Rect.fromLTWH(inRow.dx, inRow.dy, to.width, shape.height / scale),
                _radius / scale,
              ),
              child: child,
            ),
          );
        },
      ),
    );
  }

  /// The shape's body under the full card's face: a card's surface and shadow, there while it
  /// travels and gone once the full card stands in its place.
  Widget _plateLayer(ThemeData theme) {
    return AnimatedBuilder(
      animation: _shown,
      builder: (context, _) {
        if (!_morphs || _shown.value >= 1) return const SizedBox.shrink();
        return Stack(
          children: [
            Positioned.fromRect(
              rect: _shape,
              child: Opacity(
                opacity: 1 - _plate.value,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(_radius),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10 + 0.10 * math.sin(math.pi * _travel.value)),
                        blurRadius: 8 + 22 * math.sin(math.pi * _travel.value),
                        offset: Offset(0, 2 + 8 * math.sin(math.pi * _travel.value)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The small card's own face on the shape, stretching with it and giving way to the full
  /// card's.
  Widget _tileLayer() {
    return AnimatedBuilder(
      animation: _shown,
      builder: (context, _) {
        final tiles = widget.tiles;
        final from = _from;
        if (tiles == null || from == null || !_morphs || _tileFace.value >= 1) return const SizedBox.shrink();
        return Stack(
          children: [
            Positioned.fromRect(
              rect: _shape,
              child: IgnorePointer(
                child: Opacity(
                  key: const ValueKey<String>(CardStackView.morphTileKey),
                  opacity: 1 - _tileFace.value,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(_radius),
                    child: FittedBox(
                      fit: BoxFit.fitWidth,
                      alignment: Alignment.topCenter,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox.fromSize(size: from.size, child: tiles.build(context, _morphing)),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return overlayDismissScope(
      enabled: true,
      // The grid shows through while the cards come and go.
      opaque: false,
      // The swipe has slid the cards away already.
      onDismiss: () {
        widget.tiles?.hide(null);
        _from = null;
        widget.onClose();
      },
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_close());
        },
        // Over the grid, which shows through while the cards come and go.
        child: Material(
          key: const ValueKey<String>(CardStackView.viewKey),
          type: MaterialType.transparency,
          child: Stack(
            key: _view,
            fit: StackFit.expand,
            children: [
              FadeTransition(opacity: _scrim, child: ColoredBox(color: theme.scaffoldBackgroundColor)),
              _plateLayer(theme),
              NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                // The tapped card starts at the top: the cards before it are laid out upwards
                // from there, so they need no known heights.
                child: CustomScrollView(
                  center: _center,
                  physics: const AlwaysScrollableScrollPhysics(),
                  // A card on its way from its small card is drawn outside the list's edges.
                  clipBehavior: Clip.none,
                  slivers: [
                    const SliverToBoxAdapter(child: SizedBox(height: kDictionaryCardHorizontalMargin)),
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, i) => _card(context, _first - 1 - i),
                        childCount: _first,
                      ),
                    ),
                    SliverPadding(
                      key: _center,
                      padding: const EdgeInsets.only(top: kDictionaryCardHorizontalMargin),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => _card(context, _first + i),
                          childCount: math.max(0, widget.itemCount - _first),
                        ),
                      ),
                    ),
                    // Past the end, room for the floating buttons and Apple's floating tab bar.
                    SliverToBoxAdapter(child: SizedBox(height: 96 + MediaQuery.paddingOf(context).bottom)),
                  ],
                ),
              ),
              _tileLayer(),
              CardsFloatingButtons(
                opacity: _others,
                children: [
                  widget.viewButton,
                  FloatingRoundButton(
                    key: const ValueKey<String>(CardStackView.closeKey),
                    symbol: 'xmark',
                    icon: Icons.close,
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: () => unawaited(_close()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The travelling shape, in the full card's own coordinates.
class _ShapeClipper extends CustomClipper<RRect> {
  const _ShapeClipper(this.rect, this.radius);

  final Rect rect;
  final double radius;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool shouldReclip(_ShapeClipper oldClipper) => oldClipper.rect != rect || oldClipper.radius != radius;
}

/// A full card that takes the height it is given (a symbol's, a rule's) in a [CardStackView]:
/// the word card's width, a card's shape, never taller than most of the screen.
class CardStackItem extends StatelessWidget {
  const CardStackItem({super.key, required this.child});

  final Widget child;

  static const aspect = 1.4;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, 520.0);
        final height = math.min(dictionaryCardContentWidth(width) * aspect, screen.height * 0.7);
        return Padding(
          padding: dictionaryCardRowPadding(),
          // The room past the last card clears the bottom bar; a card keeps none of its own,
          // so the cards lie as close as the word cards.
          child: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: MediaQuery.removePadding(context: context, removeBottom: true, child: child),
            ),
          ),
        );
      },
    );
  }
}
